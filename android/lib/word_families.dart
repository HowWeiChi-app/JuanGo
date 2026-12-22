import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// 同字族：demonstration 排在 demonstrate 下面並縮排，熟練度和複習各自分開。
/// 對照表 families.json 是人工看過的（{延伸字: 原字}），和 iOS 的 WordFamilies.swift 共用同一份；只靠字尾會把 tail 和 tailor 湊在一起。
abstract final class WordFamilies {
  static Map<String, String> _root = const {};

  static Future<void> load() async =>
      loadFromJson(await rootBundle.loadString('assets/families.json'));

  static void loadFromJson(String json) =>
      _root = (jsonDecode(json) as Map).cast<String, String>();

  /// 同字族的字移到一起：原字在前，其他縮排在後，位置是這一族最先出現的地方。沒有存原字時，最先出現的那個帶頭
  static List<(T, bool)> arrange<T>(List<T> items, String Function(T) term) {
    String key(T x) {
      final t = term(x).toLowerCase();
      return _root[t] ?? t;
    }

    final groups = <String, List<T>>{};
    for (final x in items) {
      (groups[key(x)] ??= []).add(x);
    }
    return [
      for (final MapEntry(key: root, value: group) in groups.entries) ...[
        for (final x in group)
          if (term(x).toLowerCase() == root) (x, false),
        for (final (i, x)
            in group.where((x) => term(x).toLowerCase() != root).indexed)
          (x, i > 0 || group.any((y) => term(y).toLowerCase() == root)),
      ],
    ];
  }
}
