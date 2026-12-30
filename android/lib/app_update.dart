// 自己抓更新（Android）：打開 App 時從 Supabase 的 juango_app_releases 找比這支 App 新的 android 安裝檔，
// 有的話跳提醒，按「下載」用瀏覽器抓 APK，點開就能覆蓋安裝。安裝檔本身還是放在 GitHub Release。
// 上架新版：tools/發版.sh 會印出要貼去 Supabase 的那一列（supabase/40_App更新.sql）。
// Google Play 版（fromPlay）不能自己抓安裝檔：一天最多提醒一次，按「更新」開 Play 的捲字頁面。
// 所以 Play 那邊真的可以下載之後，才能新增那一列。
// iPhone 版看的是 TestFlight（juango_testflight）和 App Store，不走這裡。

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'cloud.dart';
import 'widgets.dart';
import 'word_report.dart';

class AppUpdate {
  static final manifest = Uri.parse(
    '${CloudConfig.url}/rest/v1/juango_app_releases'
    '?select=version,build,notes,url&platform=eq.android&order=created_at.desc&limit=50',
  );

  /// 從列表挑出比這支 App 新、而且最新的一筆（先比版號，同版號再比 build）；網址不是 https 的略過
  static Map<String, dynamic>? newest(List<dynamic> rows) {
    Map<String, dynamic>? best;
    for (final e in rows) {
      if (e is! Map) continue;
      final r = e.cast<String, dynamic>();
      final v = '${r['version'] ?? '0'}';
      final b = (r['build'] as num?)?.toInt() ?? 0;
      if (!'${r['url'] ?? ''}'.startsWith('https://') ||
          !isNewer(v, b, appVersion, appBuild)) {
        continue;
      }
      if (best == null ||
          isNewer(
            v,
            b,
            '${best['version']}',
            (best['build'] as num?)?.toInt() ?? 0,
          )) {
        best = r;
      }
    }
    return best;
  }

  /// 一次開啟只問一次
  static bool _asked = false;

  /// 先比版號（逐段比數字），同版號才比 build：build 每個新版都從 1 開始（iOS 的 WhatsNew.isNewer 同一套）
  static bool isNewer(String v, int b, String than, int thanBuild) {
    final x = v.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final y = than.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    for (var i = 0; i < (x.length > y.length ? x.length : y.length); i++) {
      final a = i < x.length ? x[i] : 0, c = i < y.length ? y[i] : 0;
      if (a != c) return a > c;
    }
    return b > thanBuild;
  }

  static const _dayKey = 'appUpdate.day';
  static String _day(DateTime d) => d.toIso8601String().substring(0, 10);

  /// Play 版今天還沒提醒過
  static bool dueToday(String? last, DateTime now) => last != _day(now);

  static const store =
      'https://play.google.com/store/apps/details?id=me.howweichi.juango';

  static Future<void> check(BuildContext Function() context) async {
    if (_asked || !Platform.isAndroid) return;
    try {
      final p = await SharedPreferences.getInstance();
      if (fromPlay && !dueToday(p.getString(_dayKey), DateTime.now())) return;
      final r = await http
          .get(manifest, headers: {'apikey': CloudConfig.key})
          .timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) return;
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      if (j is! List) return;
      final a = newest(j);
      if (a == null) return;
      final build = (a['build'] as num?)?.toInt() ?? 0;
      final url = '${a['url']}';
      final c = context();
      if (_asked || !c.mounted) return;
      _asked = true;
      if (fromPlay) await p.setString(_dayKey, _day(DateTime.now()));
      if (!c.mounted) return;
      await show(
        c,
        version: '${a['version']}',
        build: build,
        notes: '${a['notes'] ?? ''}'.trim(),
        url: url,
      );
    } catch (e) {
      debugPrint('檢查更新失敗：$e');
    }
  }

  /// 有新版本的提醒；開發者選項會不帶 [url] 直接打開來看
  static Future<void> show(
    BuildContext c, {
    required String version,
    required int build,
    required String notes,
    String? url,
    bool play = fromPlay,
  }) => showAlert(
    c,
    '有新版本',
    message: [
      '捲字 $version（$build）',
      if (notes.isNotEmpty) notes,
      play ? '前往 Google Play 更新，學習紀錄將保留。' : '下載完成後點開安裝檔即可更新，學習紀錄將保留。',
    ].join('\n\n'),
    actions: [
      const AlertAction('稍後'),
      AlertAction(
        play ? '更新' : '下載',
        bold: true,
        onTap: () {
          if (url == null) return;
          unawaited(
            launchUrl(
              Uri.parse(play ? store : url),
              mode: LaunchMode.externalApplication,
            ),
          );
        },
      ),
    ],
  );
}
