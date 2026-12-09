// 字庫戰爭進度同步：通關進度、圖鑑、進行中的局跟著帳號走（supabase/38_字庫戰爭同步.sql）。
// 合併在伺服器算。局的格式和 iOS 共用（亂數狀態是有號 64 位元，Dart 的 int 本來就是），讀不懂就略過。
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../cloud.dart';
import 'ww_dex.dart';
import 'ww_run.dart';

class WWSyncReply {
  final String season;
  final int progress;
  final Map<String, WWRecord> dex;
  final WordWarRun? run;
  final int runAt;
  const WWSyncReply(this.season, this.progress, this.dex, this.run, this.runAt);
}

class WWSync {
  static const _runAtKey = 'wordwar.runAt';

  static Future<int> runAt() async => (await SharedPreferences.getInstance()).getInt(_runAtKey) ?? 0;
  static Future<void> setRunAt(int v) async => (await SharedPreferences.getInstance()).setInt(_runAtKey, v);
  /// 本機的局最後一次存檔的時間（毫秒）；清掉局也算一次
  static Future<void> touch() => setRunAt(DateTime.now().millisecondsSinceEpoch);

  /// 開新局（supabase/39_字庫戰爭開局.sql）：回傳要玩的局——帳號上已有進行中的就是那一局；null 是今天的免費場用完
  static Future<WordWarRun?> open({required String season, required WordWarRun run}) async {
    await touch();
    final j = await Cloud.shared.rpc('wordwar_open', {
      'p_season': season,
      'p_run': run.toJson(),
      'p_run_at': await runAt(),
      'p_platform': 'android',
    }, const Duration(seconds: 15)) as Map;
    if (j['ok'] != true) return null;
    if (j['resumed'] != true) return run;
    final r = WordWarRun.fromJson(j['run'] as Map)..purgeUnknown();
    await setRunAt((j['run_at'] as num).toInt());
    return r;
  }

  static Future<WWSyncReply?> sync({required String season, required int progress, required WordWarRun? run}) async {
    if (!Cloud.shared.signedIn) return null;
    try {
      final dex = await WWRecord.all();
      final r = await Cloud.shared.rpc('wordwar_sync', {
        'p_season': season,
        'p_progress': progress,
        'p_dex': {for (final e in dex.entries) e.key: e.value.toJson()},
        'p_run': run?.toJson(),
        'p_run_at': await runAt(),
        'p_platform': 'android',
      }, const Duration(seconds: 15));
      if (r is! Map) return null;
      WordWarRun? remote;
      final raw = r['run'];
      if (raw is Map) {
        try {
          remote = WordWarRun.fromJson(raw)..purgeUnknown();
        } catch (_) {}
      }
      final d = <String, WWRecord>{};
      final rd = r['dex'];
      if (rd is Map) {
        for (final e in rd.entries) {
          try {
            d[e.key as String] = WWRecord.fromJson(e.value as Map);
          } catch (_) {}
        }
      }
      return WWSyncReply(r['season'] as String? ?? '', (r['progress'] as num?)?.toInt() ?? 0, d, remote, (r['run_at'] as num?)?.toInt() ?? 0);
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveDex(Map<String, WWRecord> d) async =>
      (await SharedPreferences.getInstance()).setString('wordwar.dex', jsonEncode({for (final e in d.entries) e.key: e.value.toJson()}));
}
