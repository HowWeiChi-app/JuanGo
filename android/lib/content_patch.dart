// 內建字典的線上修正檔（tools/content/發布修正.py 產生），放在 Supabase 的 juango_content_patch。
// 下載後存在本機，下次開 App 時蓋在內建字典上。欄位只有在目前內容還是舊版（was）時才換。
// iPhone 版是 ios/JuanGo/ContentPatch.swift（從 CloudKit 下載），規則要一樣。

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'cloud.dart';
import 'ink.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets.dart';
import 'squircle.dart';

/// 已存單字的中文意思和英文解釋跟著修正檔換。只換還是舊內建內容的，使用者選過、改過的不動。
/// iPhone 是 ios/JuanGo/SavedWordFix.swift，案例共用 tools/tests/已存單字修正案例.json。
class SavedWordFix {
  /// [p] 是修正檔的一筆。有改就回傳 true
  static bool apply(Word w, Map<String, dynamic> p) {
    final set = p['set'] as Map<String, dynamic>;
    final was = p['was'] as Map<String, dynamic>?;
    final zh = (set['zh'] as List?)?.cast<String>();
    bool isNew() => zh != null && listEquals(w.meanings, zh);
    var changed = false;
    final blank = w.meanings.every((m) => m.isEmpty); // 存的時候字典還沒有這個字
    if (zh != null &&
        zh.isNotEmpty &&
        !isNew() &&
        (blank ||
            (was?['zh'] as List? ?? const []).any(
              (o) => listEquals((o as List).cast<String>(), w.meanings),
            ))) {
      w.meanings = List.of(zh);
      changed = true;
    }
    // 空的解釋可能是刻意清掉的（單字表教的是別的意思），意思和字典一樣才補
    final def = set['def'] as String?;
    if (def != null &&
        def != w.definition &&
        (w.definition.isEmpty
            ? isNew()
            : (was?['def'] as List? ?? const []).contains(w.definition))) {
      w.definition = def;
      changed = true;
    }
    if (!blank || !isNew()) return changed;
    if (w.pos.isEmpty) w.pos = set['pos'] as String? ?? '';
    if (w.ipa.isEmpty) w.ipa = set['ipa'] as String? ?? '';
    if (w.example.isEmpty && set['ex'] != null) {
      w.example = set['ex'] as String;
      w.exampleZh = set['exZh'] as String? ?? '';
    }
    return true;
  }
}

class ContentPatch {
  static int version = 0;
  static int reset = 0;
  static List<Map<String, dynamic>> entries = const [];

  static List<Map<String, dynamic>> exams = const [];
  static Future<void>? _loading;

  static Future<File> _file() async => File(
    '${(await getApplicationSupportDirectory()).path}/content-patch.json',
  );

  /// 字典和考古題同時載入，只讀一次檔
  static Future<void> load() => _loading ??= _load();

  /// App 內建發版當時的修正檔，和下載的兩份取版本新的
  static Future<void> _load() async {
    try {
      _use(await rootBundle.loadString('assets/content_patch.json'));
    } catch (e) {
      debugPrint('content patch: $e');
    }
    try {
      final f = await _file();
      if (!f.existsSync()) return;
      _use(await f.readAsString());
    } catch (e) {
      debugPrint('content patch: $e');
    }
  }

  static void _use(String text) {
    final j = jsonDecode(text) as Map<String, dynamic>;
    if (j['version'] as int < version) return;
    version = j['version'] as int;
    reset = j['reset'] as int? ?? 0;
    entries = (j['entries'] as List).cast<Map<String, dynamic>>();
    exams = (j['exams'] as List? ?? const []).cast<Map<String, dynamic>>();
  }

  /// [list] 是 words.json 解出來的原始資料
  static List<dynamic> apply(
    List<dynamic> list,
    List<Map<String, dynamic>> patch,
  ) {
    final index = <String, Map<String, dynamic>>{};
    for (final e in list.cast<Map<String, dynamic>>()) {
      index.putIfAbsent(e['w'] as String, () => e);
    }
    for (final p in patch) {
      final set = p['set'] as Map<String, dynamic>;
      final was = p['was'] as Map<String, dynamic>?;
      final e = index[p['w']];
      if (e == null) {
        if (was == null) list.add({'w': p['w'], ...set});
        continue;
      }
      for (final field in set.keys) {
        final old = was?[field] as List?;
        final now = jsonEncode(e[field] ?? '');
        if (old != null && old.any((o) => jsonEncode(o) == now)) {
          e[field] = set[field];
        }
      }
    }
    return list;
  }

  /// 整年的考古題；rev 比 App 內建的大才換
  static List<dynamic> applyExams(
    List<dynamic> list,
    List<Map<String, dynamic>> patch,
  ) {
    int kind(dynamic e) =>
        const [null, 'tve', 'cap'].indexOf(e['exam'] as String?); // 沒寫的是學測
    for (final e in patch) {
      final i = list.indexWhere(
        (o) => o['year'] == e['year'] && kind(o) == kind(e),
      );
      if (i < 0) {
        list.add(e);
      } else if ((e['rev'] ?? 0) > (list[i]['rev'] ?? 0)) {
        list[i] = e;
      }
    }
    list.sort((a, b) {
      final k = kind(a).compareTo(kind(b));
      return k != 0 ? k : (b['year'] as int).compareTo(a['year'] as int);
    });
    return list;
  }

  static Uri _query(String select) => Uri.parse(
    '${CloudConfig.url}/rest/v1/juango_content_patch'
    '?select=$select&version=gt.$version&order=version.desc&limit=1',
  );

  static Future<Map<String, dynamic>?> _get(String select) async {
    try {
      final r = await http
          .get(_query(select), headers: {'apikey': CloudConfig.key})
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return null;
      final rows = jsonDecode(utf8.decode(r.bodyBytes)) as List;
      return rows.isEmpty ? null : rows.first as Map<String, dynamic>;
    } catch (e) {
      debugPrint('content patch: $e');
      return null;
    }
  }

  /// 使用者同意後才下載；[progress] 是 0…1（[size] 是發布時記下的大小）
  static Future<bool> download(int size, ValueNotifier<double> progress) async {
    final client = http.Client();
    try {
      final req = http.Request('GET', _query('version,entries,exams'))
        ..headers['apikey'] = CloudConfig.key;
      final r = await client.send(req).timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return false;
      final total = r.contentLength ?? size;
      final bytes = <int>[];
      await for (final chunk in r.stream.timeout(const Duration(seconds: 30))) {
        bytes.addAll(chunk);
        // 傳輸的大小只是估計值，完成前最多顯示 99%
        if (total > 0) progress.value = min(bytes.length / total, 0.99);
      }
      final rows = jsonDecode(utf8.decode(bytes)) as List;
      if (rows.isEmpty) return false;
      final f = await _file();
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(jsonEncode(rows.first), flush: true);
      await tmp.rename(f.path);
      progress.value = 1;
      return true;
    } catch (e) {
      debugPrint('content patch: $e');
      return false;
    } finally {
      client.close();
    }
  }

  /// 開 App 時有新版就先問（只查版本、大小和項目），同意才下載
  static Future<void> offer(BuildContext Function() context) async {
    final head = await _get('version,size,summary');
    if (head == null || !context().mounted) return;
    final size = head['size'] as int? ?? 0;
    final summary = '${head['summary'] ?? ''}';
    var yes = false;
    await showAlert(
      context(),
      '下載更新？',
      message: [
        summary.isEmpty ? '有新內容' : summary,
        if (size > 0) '大小約 ${(size / 1024).ceil()} KB',
      ].join('\n'),
      actions: [
        const AlertAction('稍後'),
        AlertAction('下載', bold: true, onTap: () => yes = true),
      ],
    );
    if (!yes || !context().mounted) return;
    final progress = ValueNotifier(0.0);
    // 檔案很小時一閃就過，視窗至少停 1.2 秒讓人看得到進度
    final done = Future.wait([
      download(size, progress),
      Future.delayed(const Duration(milliseconds: 1200), () => false),
    ]).then((r) => r.first);
    await showDialog<void>(
      context: context(),
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (_) => _DownloadDialog(progress, done, size),
    );
    if (!context().mounted) return;
    final ok = await done;
    if (!context().mounted) return;
    // 完成／失敗用一般的自製 alert，動畫跟其他視窗一樣
    await showAlert(
      context(),
      ok ? '下載完成' : '下載失敗',
      message: ok ? '下次開啟 App 後生效。' : '下次開啟 App 再試。',
    );
  }
}

String _size(num bytes) => bytes < 1000000
    ? '${(bytes / 1000).round()} KB'
    : '${(bytes / 1000000).toStringAsFixed(1)} MB';

/// 下載中的視窗：樣子照自製 alert，下載一結束就自己關掉
class _DownloadDialog extends StatefulWidget {
  const _DownloadDialog(this.progress, this.done, this.size);
  final ValueNotifier<double> progress;
  final Future<bool> done;
  final int size;

  @override
  State<_DownloadDialog> createState() => _DownloadDialogState();
}

class _DownloadDialogState extends State<_DownloadDialog> {
  @override
  void initState() {
    super.initState();
    widget.done.whenComplete(() {
      if (mounted) Navigator.of(context).pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final size = widget.size;
    return PopScope(
      canPop: false,
      child: Dialog(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 44),
        child: InkBox(
          fill: menuSurface(p),
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('下載中', style: ts(F.headline, w: w6)),
              const SizedBox(height: 10),
              ValueListenableBuilder(
                valueListenable: widget.progress,
                // 一段一段收到的資料用動畫接起來
                builder: (_, target, _) => TweenAnimationBuilder<double>(
                  tween: Tween(end: target),
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeOut,
                  builder: (_, v, _) => Column(
                    children: [
                      ClipPath(
                        clipper: ShapeBorderClipper(
                          shape: SquircleBorder(radius: 4),
                        ),
                        child: LinearProgressIndicator(
                          value: v,
                          minHeight: 8,
                          color: p.accent,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${(v * 100).floor()}%',
                            style: ts(F.foot + 1, c: p.sec),
                          ),
                          if (size > 0)
                            Text(
                              '${_size(v * size)} / ${_size(size)}',
                              style: ts(F.foot + 1, c: p.sec),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
