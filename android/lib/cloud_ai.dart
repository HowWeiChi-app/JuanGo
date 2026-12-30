// 捲字雲端 AI（Pro）：伺服器（supabase/functions/ai）轉送到 Anthropic 的 Claude，Pro 有每天和每週的額度，按花費算（supabase/50_AI額度.sql）。和 iPhone 版走同一個端點。
// App 不帶任何 AI 金鑰，用登入的帳號呼叫；伺服器檢查 Pro、配額，提示詞也在伺服器組。iPhone 版對照 ios/JuanGo/Cloud.swift 的 CloudAI。

import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/widgets.dart' show BuildContext;

import 'cloud.dart';
import 'dev_demo.dart';
import 'dev_log.dart';
import 'settings.dart';
import 'dictionary.dart';
import 'mistake_analysis.dart';
import 'models.dart';
import 'pro.dart';
import 'widgets.dart' show AlertAction, showAlert;

class CloudAI {
  static Uri get endpoint =>
      Uri.parse('${CloudConfig.url}/functions/v1/ai/chat/completions');

  /// 有 Pro 而且登入了（iPhone 的 CloudAI.eligible）
  static bool get eligible =>
      ProStore.shared.has(ProFeature.cloudAI) && Cloud.shared.signedIn;

  /// 有 Pro、登入了，而且設定裡打開了「雲端 AI」才能用（和 iPhone 的 CloudAI.available 一樣）
  static bool get available => eligible && AppSettings.shared.cloudAI;

  /// 要問「使用雲端 AI？」：登入後第一次、還沒同意也還沒拒絕過（iOS 的 RootView.askCloudAI；Android 沒有內建模型，所以不看 onDevice）。
  static bool get _shouldAsk {
    final s = AppSettings.shared;
    return s.onboarded && !s.cloudAIAsked && !s.cloudAI && eligible;
  }

  static bool _asking = false;

  /// 送任何內容給第三方 AI 之前先問一次。main.dart 在啟動的提醒跳完後、以及登入或升級 Pro 時呼叫；
  /// 視窗關掉（不論按哪一個、點旁邊）就記下來，之後不再問
  static Future<void> ask(BuildContext Function() context) async {
    if (_asking || !_shouldAsk) return;
    _asking = true;
    await showAlert(
      context(),
      '使用雲端 AI？',
      message: disclosure,
      actions: [
        const AlertAction('不同意'),
        AlertAction(
          '同意',
          bold: true,
          onTap: () => AppSettings.shared.update((s) => s.cloudAI = true),
        ),
      ],
    );
    AppSettings.shared.update((s) => s.cloudAIAsked = true);
    _asking = false;
  }

  /// 字典用的名稱（設定頁「目前使用」和單字區的摘要）
  static String get translatorName =>
      AppSettings.shared.aiTranslate ? sourceName(cloudFirst) : '關閉';

  static String sourceName(bool cloud) =>
      cloud ? '捲字雲端 AI' : '離線翻譯（Google ML Kit）';

  /// 查意思先用雲端 AI（true）還是離線翻譯；前一個查不到才換另一個
  static bool get cloudFirst =>
      available && AppSettings.shared.aiFirst != 'device';

  /// iPhone 版的說明文字（照抄，Android 的雲端 AI 也是 Claude）
  static const disclosure =
      '字典未收錄的單字及需要例句的單字（含詞性、意思）會經由捲字伺服器傳送至 Anthropic 公司的 Claude AI 產生翻譯與例句，不會附上您的姓名或 Email。產生的解釋與例句會儲存於捲字資料庫供其他使用者共用，且不記錄查詢者。使用「AI 錯因分析」時，另會傳送常錯的單字、錯誤次數與答錯時的答案，分析結果僅儲存於您的手機。您可隨時於設定中關閉。';

  /// 和 iPhone 一樣：有伺服器的中文訊息就直接顯示（例如「雲端 AI 是捲字 Pro 的功能」），沒有才寫 HTTP 狀態碼
  static String _aiMessage(CloudFailure e) {
    final m = RegExp(r'^(.*)（(\d{3})）$').firstMatch(e.message);
    if (m == null) return e.message;
    final text = m.group(1)!;
    return text == '伺服器錯誤' ? '雲端 AI 暫時無法使用（HTTP ${m.group(2)}）' : text;
  }

  /// 單字的中文意思（和 iPhone 的 word_info 任務一樣）：只送單字，提示詞在伺服器。回傳第一個意思，拿不到就 null
  static Future<String?> translateWord(String term) async {
    final t = term.trim();
    if (t.isEmpty) return null;
    if (!available)
      throw const CloudFailure('雲端 AI 需於設定的「AI 功能」中開啟，並需要 Pro 及登入');
    final List<int> bytes;
    try {
      bytes = await Cloud.shared.sendBytes(
        endpoint,
        'POST',
        body: utf8.encode(
          jsonEncode({
            'task': 'word_info',
            'words': [t],
          }),
        ),
        timeout: const Duration(seconds: 40),
      );
    } on CloudFailure catch (e) {
      DevLog.add('ai', '雲端 AI 失敗：$e');
      throw CloudFailure(_aiMessage(e));
    }
    final o = jsonDecode(utf8.decode(bytes, allowMalformed: true));
    Object? content;
    if (o is Map && o['choices'] is List && (o['choices'] as List).isNotEmpty) {
      final first = (o['choices'] as List).first;
      if (first is Map && first['message'] is Map) {
        content = (first['message'] as Map)['content'];
      }
    }
    if (content is! String) throw const CloudFailure('回應格式錯誤');
    final a = content.indexOf('{'), b = content.lastIndexOf('}');
    if (a < 0 || b <= a) return null;
    final obj = jsonDecode(content.substring(a, b + 1));
    if (obj is! Map) return null;
    final info = obj[t.toLowerCase()] ?? obj[t];
    if (info is! Map) return null;
    final m = info['meanings'];
    final list = m is List ? m : (m is String ? [m] : const <Object?>[]);
    for (final x in list) {
      if (x is String && x.trim().isNotEmpty) return x.trim();
    }
    return null;
  }

  /// AI 錯因分析：送常錯的單字，提示詞在伺服器；結果不進共用快取。沒有共同原因回空的，連不上等問題才丟 CloudFailure
  static Future<List<MistakeGroup>> mistakes(
    List<Mistake> list,
    Word? Function(String) word,
  ) async {
    if (!available)
      throw const CloudFailure('雲端 AI 需於設定的「AI 功能」中開啟，並需要 Pro 及登入');
    final text = await _send(timeout: const Duration(seconds: 100), {
      // 伺服器最多想 90 秒
      'task': 'analysis',
      'words': [
        for (final m in list)
          {
            'word': m.term,
            'pos': word(m.term)?.pos ?? '',
            'meaning': word(m.term)?.meanings.take(3).join('、') ?? '',
            'count': m.count,
            'answers': m.answers,
          },
      ],
    });
    final groups = MistakeReport.parse(
      text,
      sent: {for (final m in list) m.term},
      known: (w) => Dict.lookup(w)?.w == w,
    );
    // 空的只代表「沒有共同原因」；看不懂的回覆算失敗，舊的結果才不會被清掉
    if (groups.isEmpty && !MistakeReport.foundNone(text))
      throw const CloudFailure('AI 沒有回傳可用的分析，請稍後再試');
    return groups;
  }

  /// 一次對話，回傳 AI 的文字；不能用（沒登入、配額用完、沒網路…）就丟 CloudFailure
  static Future<String> complete(
    String prompt, {
    double temperature = 0.3,
  }) async {
    if (!available)
      throw const CloudFailure('雲端 AI 需於設定的「AI 功能」中開啟，並需要 Pro 及登入');
    return _send({
      'model': 'agnes-3.0-flash', // 伺服器會換成自己設定的模型
      'temperature': temperature,
      'messages': [
        {
          'role': 'system',
          'content': 'English→Traditional Chinese (Taiwan) helper for high-school students. Never use Simplified Chinese.',
        },
        {'role': 'user', 'content': prompt},
      ],
    });
  }

  /// 送出一個要求，回傳 AI 的文字
  static Future<String> _send(
    Map<String, Object?> body, {
    Duration timeout = const Duration(seconds: 40),
  }) async {
    if (fake case final f?) return f(body);
    final List<int> bytes;
    try {
      bytes = await Cloud.shared.sendBytes(
        endpoint,
        'POST',
        body: utf8.encode(jsonEncode(body)),
        timeout: timeout,
      );
    } on CloudFailure catch (e) {
      DevLog.add('ai', '雲端 AI 失敗：$e');
      throw CloudFailure(_aiMessage(e));
    }
    final o = jsonDecode(utf8.decode(bytes, allowMalformed: true));
    Object? text;
    if (o is Map && o['choices'] is List && (o['choices'] as List).isNotEmpty) {
      final first = (o['choices'] as List).first;
      if (first is Map && first['message'] is Map) {
        text = (first['message'] as Map)['content'];
      }
    }
    if (text is! String) throw const CloudFailure('回應格式錯誤');
    return text;
  }

  /// 測試用：不連網路，直接給回覆
  @visibleForTesting
  static Future<String> Function(Map<String, Object?> body)? fake;

  /// 回覆裡的第一個 JSON 物件（容許 ```json 和前後多餘的字）
  static Map<String, dynamic>? jsonObject(String text) {
    final a = text.indexOf('{'), b = text.lastIndexOf('}');
    if (a < 0 || b <= a) return null;
    try {
      final v = jsonDecode(text.substring(a, b + 1));
      return v is Map<String, dynamic> ? v : null;
    } catch (_) {
      return null;
    }
  }

  /// 字級決定句子難度（supabase/functions/ai/handler.ts 和 iOS 的 ExampleLevel 同一張表）
  static String difficulty(String level) {
    if (const ['1', '2', '國中小'].contains(level)) {
      return 'Write 6 to 10 words, one simple clause, using only very common words.';
    }
    if (const ['3', '4', '', '—'].contains(level)) {
      return "Write 10 to 14 words, never more than 16, in the style of Taiwan's GSAT (學測) English exam, with just enough context to show the meaning.";
    }
    if (level == '多益') {
      return 'Write 10 to 16 words, never more than 18, set in a workplace or business situation, with context that shows the meaning.';
    }
    return 'Write 14 to 22 words (never more than 22) in the formal style of a Taiwan university entrance exam vocabulary question: the context should let a reader infer the target word.';
  }

  /// 換一句：依字級寫一句跟 [avoid] 不同的新句子（不讀快取；寫不出來回 null）
  static Future<({String en, String zh})?> rewrite(
    DictEntry e,
    String avoid,
  ) async {
    final text = await complete(
      'Word: ${e.w}\nPart of speech: ${e.pos}\nMeaning: ${e.zh.take(3).join('、')}'
      '${e.def.isEmpty ? '' : ' (${e.def})'}\n'
      'Use the word "${e.w}" itself in the sentence (an ending like -s, -ed or -ing is fine, a different word of the same family is not).\n'
      '${difficulty(e.lv)}\n'
      'Write about the world itself, never about words, meanings, context or exams.'
      '${avoid.isEmpty ? '' : '\nWrite a clearly different sentence, with a different situation, from this one: "$avoid"'}\n'
      'Give the sentence and its fluent Traditional Chinese (Taiwan) translation.\nJSON only: {"en": "…", "zh": "…"}',
      temperature: 0.9,
    );
    final o = jsonObject(text);
    final en = (o?['en'] as String?)?.trim() ?? '';
    final zh = (o?['zh'] as String?)?.trim() ?? '';
    if (en.isEmpty ||
        zh.isEmpty ||
        en == avoid ||
        zh.length > 80 ||
        en.split(' ').length > 28 ||
        !WordMatch.found(e.w, en)) {
      return null;
    }
    return (en: en, zh: zh);
  }

  static final Map<String, ({String en, String zh})> _examples = {};

  /// 字典沒有例句的字：寫一句例句和中文翻譯（同一個字只問一次）
  static Future<({String en, String zh})?> example(DictEntry e) async {
    final hit = _examples[e.w];
    if (hit != null) return hit;
    final text = await complete(
      'Word: ${e.w}\nPart of speech: ${e.pos}\nMeaning: ${e.zh.take(3).join('、')}'
      '${e.def.isEmpty ? '' : ' (${e.def})'}\n'
      'Write one natural, everyday English sentence (6 to 12 words) using the word in this meaning, '
      'and its fluent Traditional Chinese (Taiwan) translation.\nJSON only: {"en": "…", "zh": "…"}',
      temperature: 0.7,
    );
    final o = jsonObject(text);
    final en = (o?['en'] as String?)?.trim() ?? '';
    final zh = (o?['zh'] as String?)?.trim() ?? '';
    if (en.isEmpty || zh.isEmpty || !WordMatch.found(e.w, en)) return null;
    return _examples[e.w] = (en: en, zh: zh);
  }

  /// 課文掃描自動校對：只修拼字（掃錯的字），不改課文用字和文法。回傳 原字 → 建議
  static Future<Map<String, String>> fixSpelling(
    List<String> words,
    String context,
  ) async {
    if (words.isEmpty) return const {};
    final text = await complete(
      'These words came from OCR of an English textbook page and may be misread.\n'
      'Words: ${words.join(', ')}\n'
      'Page excerpt: ${context.length > 1500 ? context.substring(0, 1500) : context}\n'
      'For each word that is clearly a misreading, give the intended correctly spelled word. '
      'Skip names and words that are already correct. Fix spelling only, never change wording.\n'
      'JSON only: {"misread": "correct"}',
      temperature: 0,
    );
    final o = jsonObject(text) ?? const {};
    return {
      for (final MapEntry(:key, :value) in o.entries)
        if (value is String &&
            words.contains(key) &&
            value.trim().isNotEmpty &&
            value.trim() != key)
          key: value.trim(),
    };
  }
}

/// 雲端 AI 的額度：今天和本週用了多少、什麼時候重置（supabase/50_AI額度.sql 的 ai_quota）
class AIQuota {
  const AIQuota(this.day, this.week);
  final AIQuotaWindow day, week;

  /// 讀不到（沒網路、伺服器還沒開通）就是 null，設定頁寫「目前無法讀取用量」
  static Future<AIQuota?> load() async {
    try {
      final o =
          (devDemo('ai_quota') ?? await Cloud.shared.rpc('ai_quota')) as Map;
      return AIQuota(
        AIQuotaWindow.fromJson(o['day'] as Map),
        AIQuotaWindow.fromJson(o['week'] as Map),
      );
    } catch (_) {
      return null;
    }
  }
}

class AIQuotaWindow {
  const AIQuotaWindow(this.used, this.limit, this.resetsAt);
  AIQuotaWindow.fromJson(Map<dynamic, dynamic> j)
    : used = (j['used'] as num).toInt(),
      limit = (j['limit'] as num).toInt(),
      resetsAt = DateTime.fromMillisecondsSinceEpoch(
        ((j['resets_at'] as num) * 1000).toInt(),
      );
  final int used, limit;
  final DateTime resetsAt;

  /// 有用過就至少 1%，還沒用完就不會顯示 100%
  int get percent => used <= 0 || limit <= 0
      ? 0
      : used >= limit
      ? 100
      : (used / limit * 100).round().clamp(1, 99);

  String resetText([DateTime? now]) {
    final minutes = (resetsAt.difference(now ?? DateTime.now()).inSeconds / 60)
        .ceil();
    if (minutes <= 0) return '即將重置';
    if (minutes < 60) return '$minutes 分鐘後重置';
    if (minutes < 24 * 60) {
      return '${minutes ~/ 60} 小時 ${minutes % 60} 分後重置';
    }
    String two(int n) => n.toString().padLeft(2, '0');
    return '週${'一二三四五六日'[resetsAt.weekday - 1]} '
        '${two(resetsAt.hour)}:${two(resetsAt.minute)} 重置';
  }
}
