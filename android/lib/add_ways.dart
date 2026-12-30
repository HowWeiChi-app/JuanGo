// 直接加單字的方法：拍照、相簿、檔案、貼上、分享代碼。「新增」頁和投稿課本單字共用。iOS 的在 AddWays.swift。

import 'dart:async';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'camera_page.dart';
import 'cloud.dart';
import 'models.dart';
import 'sf_icons.dart';
import 'sheets.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';
import 'word_scan.dart';
import 'word_scan_page.dart';

mixin AddWays<T extends StatefulWidget> on State<T> {
  /// 加到哪個清單；null 是我的單字
  WordList? get addTo;

  /// 正在辨識照片
  bool reading = false;

  /// 加入結果、錯誤一律用 alert（以前是畫面下方自己跳出來、3 秒後消失的提示）
  void notice(String text) {
    if (mounted) unawaited(showAlert(context, text));
  }

  /// 用朋友給的 8 碼代碼拿清單，確認後加入
  void _askCode() => promptText(
    context,
    '輸入分享代碼',
    hint: '例如 K7Q3-P9XM',
    message: '分享代碼 8 碼，於分享者設定的期限內有效。',
    confirm: '查詢',
    // iOS 不先檢查格式：代碼不對就照伺服器的錯誤訊息提示
    valid: (_) => true,
    onDone: (t) async {
      try {
        final f = await Cloud.shared.fetch(t);
        if (mounted) await confirmImport(context, f, notice);
      } on CloudFailure catch (e) {
        notice(e.message);
      }
    },
  );

  Future<void> _importFile() async {
    // iOS：文字檔讀不出來就什麼都不做，不跳提示
    (String, String)? file;
    try {
      file = await pickTextFile();
    } catch (_) {
      return;
    }
    if (file == null || !mounted) return;
    final (name, text) = file;
    if (name.toLowerCase().endsWith('.json')) {
      try {
        await confirmImport(context, AppStore.parseFile(text), notice);
      } on FormatException catch (e) {
        notice(e.message);
      }
    } else {
      _openCandidates(text);
    }
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text ?? '';
    if (!mounted) return;
    if (text.trim().isEmpty) {
      notice('未讀取到可貼上的文字');
    } else {
      _openCandidates(text);
    }
  }

  /// 拍照掃描（gallery = false）或從相簿選（gallery = true）：辨識後開選字頁，選到的字走候選字面板
  Future<void> _scanWords({required bool gallery}) async {
    final photo = gallery
        ? (await FilePicker.pickFiles(type: FileType.image)).firstOrNull?.path
        : await takePhoto(context);
    if (photo == null || !mounted) return;
    setState(() => reading = true);
    final result = await scanPhoto(photo);
    // 剛拍的原檔辨識完就刪，不留在手機裡
    if (!gallery) {
      unawaited(File(photo).delete().then((_) {}, onError: (_) {}));
    }
    if (!mounted) return result?.discard();
    setState(() => reading = false);
    if (result == null || result.words.isEmpty) {
      result?.discard();
      // iOS：辨識不到字就開候選字面板，裡面顯示「未找到英文單字」
      showCandidates(
        context,
        Candidates('', fromFile: false),
        destination: addTo,
        onDone: (n) => notice('已加入 $n 個單字'),
      );
      return;
    }
    // iOS：圈選完直接加入（配額、提示都在圈選頁裡），不再經過候選字面板
    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(
        builder: (_) => ScanWordsPage(
          result: result,
          destination: addTo,
          onDone: (n) => notice('已加入 $n 個單字'),
        ),
      ),
    );
    result.discard();
  }

  void _openCandidates(String text) => showCandidates(
    context,
    Candidates(text, fromFile: true),
    destination: addTo,
    onDone: (n) => notice('已加入 $n 個單字'),
  );

  List<Widget> addWays(Palette p) => [
    RowTile(
      leading: Icon(SFIcons.viewfinder, size: 22, color: p.accent),
      title: '拍照掃描',
      onTap: () => _scanWords(gallery: false),
    ),
    RowTile(
      leading: Icon(SFIcons.photoStack, size: 22, color: p.accent),
      title: '從相簿選取照片',
      onTap: () => _scanWords(gallery: true),
    ),
    RowTile(
      leading: Icon(SFIcons.docText, size: 22, color: p.accent),
      title: '匯入檔案',
      onTap: _importFile,
    ),
    RowTile(
      leading: Icon(SFIcons.docOnClipboard, size: 21, color: p.accent),
      title: '貼上單字清單',
      // iOS 的 CompactPillButtonStyle(prominent: true)：主題色實心、高 36、15 semibold
      trailing: PillButton(
        height: 36,
        fill: p.accent,
        fg: p.onAccent,
        onTap: _paste,
        child: Text(
          '貼上',
          style: ts(F.sub, w: w6, c: p.onAccent),
        ),
      ),
    ),
    RowTile(
      leading: Icon(
        CupertinoIcons.square_arrow_down_fill,
        size: 22,
        color: p.accent,
      ),
      title: '輸入分享代碼',
      onTap: _askCode,
    ),
  ];
}
