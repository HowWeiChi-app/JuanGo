// 字典沒有的字：查中文意思（照 iOS 的 WordTranslator）。
// 雲端 AI（有開的話）和裝置上的離線翻譯，先用哪個照設定，查不到再換另一個；設定關掉「AI 翻譯」就都不查。

import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'ai_translate.dart';
import 'cloud.dart';
import 'cloud_ai.dart';
import 'models.dart';
import 'settings.dart';
import 'store.dart';

typedef Translation = ({String text, String source});

abstract final class WordTranslator {
  static final _cache = <String, Translation>{};
  static final _filling = <String>{};

  /// 查一個字的意思；查不到、翻不出中文或功能關著回傳 null
  static Future<Translation?> meaning(String term) async {
    if (!AppSettings.shared.aiTranslate) return null;
    final key = term.trim().toLowerCase();
    if (key.isEmpty) return null;
    if (_cache[key] case final known?) return known;
    final found = CloudAI.cloudFirst
        ? await _cloud(key) ?? await _device(key)
        : await _device(key) ?? await _cloud(key);
    if (found != null) _cache[key] = found;
    return found;
  }

  static Future<Translation?> _cloud(String key) async {
    if (!CloudAI.available) return null;
    try {
      final t = usable(await CloudAI.translateWord(key));
      return t == null ? null : (text: t, source: '捲字雲端 AI');
    } on CloudFailure {
      return null; // 沒網路、額度用完（原因已寫進 Log）
    }
  }

  static Future<Translation?> _device(String key) async {
    final t = usable(
      await AiTranslate.translate(key)
          .timeout(const Duration(seconds: 20), onTimeout: () => null),
    );
    return t == null ? null : (text: t, source: 'Google ML Kit');
  }

  @visibleForTesting
  static void forget() => _cache.clear();

  /// 離線翻譯查不到的字會原樣傳回來（或只剩英文），這種不算翻譯結果
  static String? usable(String? r) =>
      r != null && RegExp('[\u4e00-\u9fff]').hasMatch(r) ? r.trim() : null;

  /// 沒有意思的單字（從照片、檔案加入時還沒翻好）：在背景一個一個補上。
  /// 補的時候使用者自己填了、或把字刪了，就不動它
  static Future<void> fill(
    Iterable<Word> words, {
    Future<Translation?> Function(String) lookup = meaning,
  }) async {
    if (!AppSettings.shared.aiTranslate) return;
    final store = AppStore.shared;
    for (final w in words.toList()) {
      if (hasMeaning(w) || !_filling.add(w.term)) continue;
      try {
        final r = await lookup(w.term);
        if (r == null || hasMeaning(w) || store.word(w.term) != w) continue;
        w.meanings = [r.text];
        store.save();
      } finally {
        _filling.remove(w.term);
      }
    }
  }

  static bool hasMeaning(Word w) => w.meanings.any((m) => m.trim().isNotEmpty);

  /// 開 App 時把之前沒翻成的補完。離線翻譯的模型還沒下載就先不動，不偷偷用流量
  static Future<void> fillMissing() async {
    final missing = AppStore.shared.words.where((w) => !hasMeaning(w)).toList();
    if (missing.isEmpty || !AppSettings.shared.aiTranslate) return;
    if (CloudAI.available || await AiTranslate.ready()) await fill(missing);
  }
}
