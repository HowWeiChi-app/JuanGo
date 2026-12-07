// 字庫戰爭線上更新包：Supabase juango_wordwar_pack（supabase/37），驗證通過才存檔
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../cloud.dart';
import 'ww_data.dart';

class WWOffer2 {
  final int version, size;
  final String summary;
  WWOffer2(this.version, this.size, this.summary);
  String get message => [summary.isEmpty ? '有新的遊戲內容' : summary, if (size > 0) '大小約 ${(size / 1024).ceil()} KB'].join('\n');
}

class WWUpdate {
  static Future<File> file() async => File('${(await getApplicationSupportDirectory()).path}/wordwar_update.json');

  /// 啟動時讀本機更新包（壞檔當沒有）
  static Future<void> loadLocal() async {
    final f = await file();
    WWBalance.pack = f.existsSync() ? WWPack.read(f.path) : null;
  }

  static Uri _q(String select) => Uri.parse('${CloudConfig.url}/rest/v1/juango_wordwar_pack?select=$select&version=gt.${WWBalance.pack?.version ?? 0}&order=version.desc&limit=1');

  static Future<WWOffer2?> check() async {
    try {
      final r = await http.get(_q('version,size,summary'), headers: {'apikey': CloudConfig.key}).timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return null;
      final rows = jsonDecode(utf8.decode(r.bodyBytes)) as List;
      if (rows.isEmpty) return null;
      final m = rows.first as Map;
      return WWOffer2(m['version'], m['size'] ?? 0, '${m['summary'] ?? ''}');
    } catch (e) {
      debugPrint('wordwar update: $e');
      return null;
    }
  }

  /// 下載、驗證、存檔；層數改了就把進度換到新清單的同一關
  static Future<bool> download() async {
    try {
      final r = await http.get(_q('data'), headers: {'apikey': CloudConfig.key}).timeout(const Duration(seconds: 30));
      if (r.statusCode != 200) return false;
      final rows = jsonDecode(utf8.decode(r.bodyBytes)) as List;
      if (rows.isEmpty) return false;
      final data = Map<String, dynamic>.from(rows.first['data'] as Map);
      if (!WWPack.fromJson(data).isValid) return false;
      final prefs = await SharedPreferences.getInstance();
      final done = prefs.getInt('wordwar.progress') ?? 0;
      final old = WWStage.all, spot = done < old.length ? old[done] : null;
      final f = await file();
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(jsonEncode(data), flush: true);
      await tmp.rename(f.path);
      WWBalance.pack = WWPack.read(f.path);
      final n = WWStage.all;
      var moved = n.length;
      if (spot != null) {
        var k = n.indexWhere((s) => s.tier == spot.tier && s.promotion == spot.promotion && (spot.promotion || s.floor >= spot.floor));
        if (k < 0) k = n.indexWhere((s) => s.tier == spot.tier && s.promotion);
        moved = k < 0 ? done : k;
      }
      await prefs.setInt('wordwar.progress', moved);
      return true;
    } catch (e) {
      debugPrint('wordwar update: $e');
      return false;
    }
  }
}
