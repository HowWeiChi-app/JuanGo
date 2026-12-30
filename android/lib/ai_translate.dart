// 離線翻譯（Google ML Kit）：英文 → 中文。在裝置上完成，不會把單字傳到伺服器。
// 模型第一次要先下載（需要網路），之後離線可用。不支援或下載失敗時回傳 null，讓介面停用或提示。
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_open_chinese_convert/flutter_open_chinese_convert.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

class AiTranslate {
  AiTranslate._();

  static final _models = OnDeviceTranslatorModelManager();
  static const _from = TranslateLanguage.english;
  static const _to = TranslateLanguage.chinese;

  /// 英文和中文的模型都已經下載好了
  static Future<bool> ready() async {
    try {
      final a = await _models.isModelDownloaded(_from.bcpCode);
      final b = await _models.isModelDownloaded(_to.bcpCode);
      return a && b;
    } catch (_) {
      return false;
    }
  }

  /// 下載英文和中文的模型；成功回傳 true
  static Future<bool> download() async {
    try {
      await _models.downloadModel(_from.bcpCode, isWifiRequired: false);
      await _models.downloadModel(_to.bcpCode, isWifiRequired: false);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 測試環境沒有 ML Kit，換成假的
  @visibleForTesting
  static Future<String?> Function(String text)? fake;

  /// 翻譯一段英文（字、片語或整段）；失敗或空白回傳 null
  static Future<String?> translate(String text) async {
    final t = text.trim();
    if (t.isEmpty) return null;
    if (fake case final f?) return f(t);
    final translator = OnDeviceTranslator(
      sourceLanguage: _from,
      targetLanguage: _to,
    );
    try {
      final r = (await translator.translateText(t)).trim();
      if (r.isEmpty) return null;
      // ML Kit 的中文輸出是簡體，轉成台灣繁體（OpenCC，離線）
      return (await ChineseConverter.convert(r, S2TW())).trim();
    } catch (_) {
      return null;
    } finally {
      try {
        await translator.close();
      } catch (_) {}
    }
  }
}
