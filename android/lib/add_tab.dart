// 新增：查字、拍照掃描、從相簿選照片、匯入檔案、貼上單字清單、分享代碼。排版照 iOS 版 ImportTab。
// 拍照掃描用 ML Kit 文件掃描加文字辨識（word_scan.dart），辨識結果走跟匯入檔案一樣的候選字清單。
// 課文書架（拍課文變電子書）用 ML Kit，入口在這頁。

import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'cloud.dart';
import 'dictionary.dart';
import 'models.dart';
import 'sense_views.dart';
import 'services.dart';
import 'sheets.dart';
import 'store.dart';
import 'textbook_pages.dart';
import 'word_scan.dart';
import 'word_scan_page.dart';
import 'theme.dart';
import 'ink.dart';
import 'widgets.dart';
import 'sf_icons.dart';

class AddTab extends StatefulWidget {
  const AddTab({super.key});
  @override
  State<AddTab> createState() => _AddTabState();
}

class _AddTabState extends State<AddTab> {
  AppStore get _store => AppStore.shared;
  final _search = TextEditingController();
  final _focus = FocusNode();
  WordList? _destination;

  String get _query => _search.text.trim();

  @override
  void initState() {
    super.initState();
    // 搜尋框有焦點時，右邊的收件匣圓鈕換成 ×（和 iOS 一樣）
    _focus.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// 加入結果、錯誤一律用 alert（以前是畫面下方自己跳出來、3 秒後消失的提示）
  void _notice(String text) {
    if (mounted) unawaited(showAlert(context, text));
  }

  void _lookup(String term, {DictEntry? preset}) {
    showWordConfirm(
      context,
      term,
      preset: preset,
      destination: _destination,
      onAdded: (_) {
        _search.clear();
        _focus.unfocus();
        _notice(
          _destination != null ? '已加入「${_destination!.name}」' : '已加入我的單字',
        );
      },
    );
  }

  void _submit([String? _]) {
    final q = _query;
    if (q.isEmpty) return;
    final first = Dict.suggestions(q);
    _lookup(
      Dict.hasChinese(q) && first.isNotEmpty ? first.first.w : q.toLowerCase(),
    );
  }

  /// 用朋友給的 8 碼代碼拿清單，確認後加入
  void _askCode() => promptText(
    context,
    '輸入分享代碼',
    hint: '例如 K7Q3-P9XM',
    message: '分享代碼 8 碼，72 小時內有效。',
    confirm: '查詢',
    // iOS 不先檢查格式：代碼不對就照伺服器的錯誤訊息提示
    valid: (_) => true,
    onDone: (t) async {
      try {
        final f = await Cloud.shared.fetch(t);
        if (mounted) await confirmImport(context, f, _notice);
      } on CloudFailure catch (e) {
        _notice(e.message);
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
        await confirmImport(context, AppStore.parseFile(text), _notice);
      } on FormatException catch (e) {
        _notice(e.message);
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
      _notice('未讀取到可貼上的文字');
    } else {
      _openCandidates(text);
    }
  }

  /// 拍照掃描（gallery = false）或從相簿選（gallery = true）：辨識後開選字頁，選到的字走候選字面板
  Future<void> _scanWords({required bool gallery}) async {
    final paths = await scanWordPhoto(gallery: gallery);
    if (paths.isEmpty || !mounted) return;
    final path = paths.first;
    final words = await recognizeScanWords(path);
    if (!mounted) return;
    if (words.isEmpty) {
      // iOS：辨識不到字就開候選字面板，裡面顯示「未找到英文單字」
      showCandidates(
        context,
        Candidates('', fromFile: false),
        destination: _destination,
        onDone: (n) => _notice('已加入 $n 個單字'),
      );
      return;
    }
    final photo = await photoSize(path);
    if (!mounted) return;
    // iOS：圈選完直接加入（配額、提示都在圈選頁裡），不再經過候選字面板
    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(
        builder: (_) => ScanWordsPage(
          path: path,
          photo: photo,
          words: words,
          destination: _destination,
          onDone: (n) => _notice('已加入 $n 個單字'),
        ),
      ),
    );
  }

  void _openCandidates(String text) => showCandidates(
    context,
    Candidates(text, fromFile: true),
    destination: _destination,
    onDone: (n) => _notice('已加入 $n 個單字'),
  );

  List<Widget> _suggestionSlivers(Palette p) {
    final list = Dict.suggestions(_query);
    return [
      // 對照字、片語的結果排在字典結果前面（iOS：senseSections）
      ...senseSlivers(
        context,
        _query,
        onPickEntry: (e) => _lookup(e.w, preset: e),
      ),
      Sec(
        children: [
          for (final e in list)
            RowTile(
              titleWidget: Row(
                children: [
                  Text(e.w, style: ts(F.headline, w: w6)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      e.zh.isEmpty ? '' : e.zh.first,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ts(F.body, c: p.sec),
                    ),
                  ),
                ],
              ),
              trailing: _store.word(e.w) != null
                  ? Icon(
                      SFIcons.checkmarkCircleFill,
                      size: 21,
                      color: p.knowInk,
                    )
                  : null,
              onTap: () => _lookup(e.w),
            ),
          if (list.isEmpty || list.first.w != _query.toLowerCase())
            // iOS：Label 在 plain 按鈕裡沒指定顏色，所以是一般文字色
            RowTile(
              leading: Icon(SFIcons.search, size: 21, color: p.ink),
              title: '查詢「$_query」',
              onTap: _submit,
            ),
        ],
      ),
    ];
  }

  Widget _recentRow(Palette p, Word w) => SwipeRow(
    actions: [
      SwipeAction('刪除', SFIcons.trash, p.destructive, () => _store.remove(w)),
    ],
    child: Builder(
      builder: (c) => Tap(
        dim: false,
        onTap: () => showWordDetail(context, w),
        onLongPress: () => showAppMenu(c, [
          MenuEntry(
            '念出來',
            icon: SFIcons.speakerWave2Fill,
            onTap: () => Speech.say(w.term),
          ),
          MenuEntry(
            '刪除',
            icon: SFIcons.trash,
            destructive: true,
            onTap: () => _store.remove(w),
          ),
        ]),
        child: RowTile(title: w.term, value: w.primaryMeaning),
      ),
    ),
  );

  String get _destinationLabel => '存到：${_destination?.name ?? '我的單字'}';

  /// 存到哪個清單（搜尋列旁邊的圓形按鈕）
  List<MenuEntry> _destinationEntries() => [
    MenuEntry(
      '我的單字',
      checked: _destination == null,
      onTap: () => setState(() => _destination = null),
    ),
    for (final l in _store.lists)
      MenuEntry(
        l.name,
        checked: _destination?.id == l.id,
        onTap: () => setState(() => _destination = l),
      ),
  ];

  List<Widget> _mainSlivers(Palette p) {
    final recent = _store.words.where((w) => w.inMyWords).toList()
      ..sort((a, b) => b.addedAt.compareTo(a.addedAt));
    final shown = recent.take(60).toList();
    return [
      Sec(
        header: '其他加入方式',
        children: [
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
        ],
      ),
      // iOS：「課文書架」分組，裡面一列「加入課文」
      const Sec(header: '課文書架', children: [BookshelfRow()]),
      if (shown.isEmpty)
        Sec(
          header: '最近新增',
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                '尚未新增任何單字。請於上方搜尋，或拍攝課本、講義、螢幕截圖。',
                style: ts(F.sub, c: p.sec),
              ),
            ),
          ],
        )
      else
        Sec(
          header: '最近新增',
          count: shown.length,
          builder: (_, i) => _recentRow(p, shown[i]),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ListenableBuilder(
      listenable: AppStore.shared,
      builder: (context, _) {
        // 清單被刪掉時，「存到」回到我的單字
        if (_destination != null &&
            !_store.lists.any((l) => l.id == _destination!.id)) {
          _destination = null;
        }
        return LargePage(
          title: '新增',
          search: Row(
            children: [
              Expanded(
                child: SearchBox(
                  controller: _search,
                  focus: _focus,
                  hint: '輸入英文單字或中文意思',
                  onChanged: (_) => setState(() {}),
                  onSubmit: _submit,
                ),
              ),
              const SizedBox(width: 10),
              // iOS：搜尋中（有焦點或有字）右側換成關閉鈕，清空搜尋並收鍵盤
              if (_focus.hasFocus || _query.isNotEmpty)
                CircleBtn(
                  icon: SFIcons.xmark,
                  size: 48, // 和收件匣圓鈕一樣大（預設 36 會小一圈）
                  label: '關閉搜尋',
                  onTap: () {
                    _search.clear();
                    _focus.unfocus();
                    setState(() {});
                  },
                )
              else
                // 墨線圓鈕走 InkPress：按下時只淡內容、外框和底色不動（和 iOS 的 OutlinedPressBox 一樣）
                MenuBtn(
                  label: _destinationLabel,
                  expand: false,
                  entries: _destinationEntries,
                  // iOS：圖示 tray.and.arrow.down，選了清單時用主題色；無障礙標籤是「存到：<清單名>」
                  button: (open) => InkPress(
                    onTap: open,
                    label: _destinationLabel,
                    radius: 24,
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Icon(
                        CupertinoIcons.tray_arrow_down,
                        size: 22,
                        color: _destination == null ? p.ink : p.accent,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          slivers: _query.isEmpty ? _mainSlivers(p) : _suggestionSlivers(p),
        );
      },
    );
  }
}
