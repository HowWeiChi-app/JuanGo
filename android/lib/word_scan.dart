// 掃描單字（第一階段）：ML Kit 文件掃描拿到照片 → ML Kit 文字辨識（拉丁文）→ 候選字清單。
// 跟 iOS 的 PhotoScanner 一樣，辨識結果分成「字典裡有的單字」和「其他字」，由使用者選了才加入。
// 圖上點字選取的畫面在 word_scan_page.dart。還沒有的：詞性判斷（NaturalLanguage）、LLM 篩選指令，Android 目前沒有對應做法。

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'dictionary.dart';
import 'models.dart';
import 'sheets.dart';

/// 拍照（gallery = false）或從相簿選（gallery = true）一張照片，回傳照片路徑；取消就回傳空清單。
Future<List<String>> scanWordPhoto({required bool gallery}) async {
  final scanner = DocumentScanner(
    options: DocumentScannerOptions(
      pageLimit: 1,
      isGalleryImport: gallery,
      documentFormats: const {DocumentFormat.jpeg},
    ),
  );
  try {
    final r = await scanner.scanDocument();
    return r.images ?? const <String>[];
  } catch (_) {
    // 使用者按取消也會丟例外，不用提示
    return const <String>[];
  } finally {
    await scanner.close();
  }
}

/// 照片上一個辨識出的英文字。box 是照片上的像素座標；entry 是字典有的字（只有它能選）。
class ScanWord {
  const ScanWord(this.text, this.box, this.entry);
  final String text;
  final ui.Rect box;
  final DictEntry? entry;

  /// 同一個字的每次出現共用一個選取鍵（跟 iOS 的 ScanToken.key 一樣）
  String get key => entry?.w ?? text.toLowerCase();
}

/// 照 Candidates 的規則篩字：只留 3 個字母以上的英文，排除功能字；字典裡有的標上 entry。
/// lookup 可以換掉，測試時用假的字典。
List<ScanWord> buildScanWords(
  Iterable<(String, ui.Rect)> raw, {
  DictEntry? Function(String)? lookup,
}) {
  final find = lookup ?? Dict.lookup;
  final ascii = RegExp(r'^[a-z]+$');
  final out = <ScanWord>[];
  for (final (text, box) in raw) {
    final t = text.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
    if (t.length < 3 ||
        !ascii.hasMatch(t) ||
        Candidates.stopwords.contains(t)) {
      continue;
    }
    out.add(ScanWord(text, box, find(t)));
  }
  return out;
}

/// 照片辨識出的英文字（拉丁文辨識器）。失敗回傳空清單。
Future<List<ScanWord>> recognizeScanWords(String path) async {
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final r = await recognizer.processImage(InputImage.fromFilePath(path));
    final raw = <(String, ui.Rect)>[
      for (final block in r.blocks)
        for (final line in block.lines)
          for (final e in line.elements) (e.text, e.boundingBox),
    ];
    return buildScanWords(raw);
  } catch (_) {
    return const <ScanWord>[];
  } finally {
    await recognizer.close();
  }
}

/// 照片的像素尺寸（座標換算要用）
Future<ui.Size> photoSize(String path) async {
  final codec = await ui.instantiateImageCodec(await File(path).readAsBytes());
  final frame = await codec.getNextFrame();
  final size = ui.Size(
    frame.image.width.toDouble(),
    frame.image.height.toDouble(),
  );
  frame.image.dispose();
  return size;
}
