// 對戰主題橫幅（對應 iOS BattleSeason.swift，supabase 46、48、49）。
// 主題名稱、說明、徽章、考試日期全部來自資料庫，App 不寫死；2026 年或主題未啟用時伺服器回傳空，橫幅隱藏。

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

import 'cloud.dart';
import 'theme.dart';

/// battle_season_info() 的回傳
class BattleSeasonInfo {
  const BattleSeasonInfo({
    this.season,
    this.slot,
    this.title,
    this.examTarget,
    this.description,
    this.badgeName,
    this.themeEnabled,
  });

  final String? season, title, examTarget, description, badgeName;
  final int? slot;
  final bool? themeEnabled;

  factory BattleSeasonInfo.fromJson(Map<String, dynamic> j) => BattleSeasonInfo(
    season: j['season'] as String?,
    slot: (j['slot'] as num?)?.toInt(),
    title: j['title'] as String?,
    examTarget: j['exam_target'] as String?,
    description: j['description'] as String?,
    badgeName: j['badge_name'] as String?,
    themeEnabled: j['theme_enabled'] as bool?,
  );
}

/// juango_battle_exam_dates 的一列（公開可讀）
class BattleExamDate {
  const BattleExamDate({
    required this.examKey,
    required this.startsOn,
    required this.endsOn,
  });

  final String examKey, startsOn, endsOn;

  factory BattleExamDate.fromJson(Map<String, dynamic> j) => BattleExamDate(
    examKey: j['exam_key'] as String? ?? '',
    startsOn: j['starts_on'] as String? ?? '',
    endsOn: j['ends_on'] as String? ?? '',
  );
}

/// 快取的整包資料：橫幅、本季結算徽章、考試日期
class BattleSeasonBundle {
  const BattleSeasonBundle({
    required this.info,
    this.badgeName,
    this.exams = const [],
  });

  final BattleSeasonInfo info;
  final String? badgeName;
  final List<BattleExamDate> exams;
}

/// 下一場考試：名稱和倒數天數（考試中是 0）
typedef NextExam = ({String name, int days});

class BattleSeasonStore {
  BattleSeasonStore._();

  /// 快取約 6 小時；打開對戰首頁時刷新
  static const ttl = Duration(hours: 6);
  static BattleSeasonBundle? _cached;
  static DateTime? _fetchedAt;

  /// 測試用：直接給一包資料，不連伺服器
  @visibleForTesting
  static BattleSeasonBundle? demo;

  /// 目前應顯示的資料；沒有主題或失敗時回傳 null（橫幅隱藏）
  static Future<BattleSeasonBundle?> bundle({bool force = false}) async {
    if (demo != null) return demo;
    final at = _fetchedAt;
    if (!force && at != null && DateTime.now().difference(at) < ttl) {
      return _cached;
    }
    if (!Cloud.shared.signedIn) return null;
    try {
      final raw = await Cloud.shared.rpc(
        'battle_season_info',
        const {},
        const Duration(seconds: 10),
      );
      final info = raw is Map<String, dynamic>
          ? BattleSeasonInfo.fromJson(raw)
          : null;
      final slot = info?.slot;
      if (info == null || info.themeEnabled != true || slot == null) {
        _cached = null;
        _fetchedAt = DateTime.now();
        return null;
      }
      final badge = await _badgeName(slot);
      final exams = await _examDates();
      final b = BattleSeasonBundle(info: info, badgeName: badge, exams: exams);
      _cached = b;
      _fetchedAt = DateTime.now();
      return b;
    } catch (_) {
      // 失敗時保留舊快取，不讓橫幅閃爍
      return _cached;
    }
  }

  /// 本季結算徽章：用 slot 查主題表（窗口期的 badge_name 會跟窗口主題走，不能用）
  static Future<String?> _badgeName(int slot) async {
    final rows = await Cloud.shared.select(
      'juango_battle_season_themes',
      query: {'select': 'slot,badge_name', 'slot': 'eq.$slot'},
    );
    if (rows is! List || rows.isEmpty) return null;
    final first = rows.first;
    return first is Map ? first['badge_name'] as String? : null;
  }

  static Future<List<BattleExamDate>> _examDates() async {
    final rows = await Cloud.shared.select(
      'juango_battle_exam_dates',
      query: {'select': 'exam_key,starts_on,ends_on'},
    );
    if (rows is! List) return const [];
    return [
      for (final r in rows)
        if (r is Map<String, dynamic>) BattleExamDate.fromJson(r),
    ];
  }

  // MARK: 考試倒數

  static String? examLabel(String key) => switch (key) {
    'gsat' => '學測',
    'cap' => '會考',
    _ => null,
  };

  /// 台灣沒有日光節約，固定 UTC+8；只留日期部分
  static DateTime _taipeiDay(DateTime t) {
    final l = t.toUtc().add(const Duration(hours: 8));
    return DateTime.utc(l.year, l.month, l.day);
  }

  /// yyyy-MM-dd → 當天 0 點（UTC，只拿來比日期）
  static DateTime? _parseDay(String s) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s);
    if (m == null) return null;
    return DateTime.utc(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
    );
  }

  /// 下一場考試（尚未結束）在 100 天內才回傳；考試中回傳 days 0
  static NextExam? nextExam(List<BattleExamDate> exams, {DateTime? now}) {
    final today = _taipeiDay(now ?? DateTime.now());
    final upcoming = <({String name, DateTime start, DateTime end})>[];
    for (final e in exams) {
      final name = examLabel(e.examKey);
      final s = _parseDay(e.startsOn);
      final end = _parseDay(e.endsOn);
      if (name == null || s == null || end == null) continue;
      if (end.isBefore(today)) continue;
      upcoming.add((name: name, start: s, end: end));
    }
    if (upcoming.isEmpty) return null;
    upcoming.sort((a, b) => a.start.compareTo(b.start));
    final next = upcoming.first;
    final days = next.start.difference(today).inDays;
    if (days < 0) return (name: next.name, days: 0);
    if (days > 100) return null;
    return (name: next.name, days: days);
  }
}

/// 對戰首頁的主題橫幅
class BattleSeasonBanner extends StatelessWidget {
  const BattleSeasonBanner({super.key, required this.bundle});

  final BattleSeasonBundle bundle;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final cd = BattleSeasonStore.nextExam(bundle.exams);
    final title = bundle.info.title ?? '';
    final desc = bundle.info.description ?? '';
    final badge = bundle.badgeName ?? '';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(title, style: ts(F.headline, w: w7)),
              ),
              if (cd != null)
                Text(
                  cd.days == 0 ? '${cd.name}考試中' : '${cd.name}倒數 ${cd.days} 天',
                  style: ts(F.cap, w: w6, c: p.accent),
                ),
            ],
          ),
          if (desc.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(desc, style: ts(F.sub, c: p.sec)),
          ],
          if (badge.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                // iOS：Label("本季結算徽章", systemImage: "rosette")
                Icon(CupertinoIcons.rosette, size: 14, color: p.accent),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    '本季結算徽章：$badge',
                    style: ts(F.foot, w: w6, c: p.accent),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
