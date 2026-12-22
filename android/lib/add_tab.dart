// 新增：查字、拍照掃描、從相簿選照片、匯入檔案、貼上單字清單、分享代碼。排版照 iOS 版 ImportTab。
// 拍照掃描用 App 裡的相機（camera_page.dart）加文字辨識（word_scan.dart）。
// 課文書架（拍課文變電子書）用 ML Kit，入口在這頁。

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

import 'add_ways.dart';
import 'book_words.dart';
import 'dictionary.dart';
import 'models.dart';
import 'pro.dart' show ProFeature;
import 'sense_views.dart';
import 'services.dart';
import 'sheets.dart';
import 'store.dart';
import 'textbook_pages.dart';
import 'theme.dart';
import 'ink.dart';
import 'widgets.dart';
import 'sf_icons.dart';

class AddTab extends StatefulWidget {
  const AddTab({super.key});
  @override
  State<AddTab> createState() => _AddTabState();
}

class _AddTabState extends State<AddTab> with AddWays {
  @override
  WordList? get addTo => _destination;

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

  void _lookup(String term, {DictEntry? preset}) {
    showWordConfirm(
      context,
      term,
      preset: preset,
      destination: _destination,
      onAdded: (_) {
        _search.clear();
        _focus.unfocus();
        notice(_destination != null ? '已加入「${_destination!.name}」' : '已加入我的單字');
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

  /// 選單停在哪一層資料夾；打開時從目前選的清單那一層開始
  String _menuFolder = '';

  /// 存到哪個清單（搜尋列旁邊的圓形按鈕）：資料夾一層一層點進去，選到清單才關
  List<MenuEntry> _destinationEntries() {
    final path = _menuFolder;
    final folders = _store.foldersIn(path), lists = _store.listsInFolder(path);
    return [
      if (path.isEmpty)
        MenuEntry(
          '我的單字',
          checked: _destination == null,
          onTap: () => setState(() => _destination = null),
        )
      else
        MenuEntry(
          FolderPath.name(path),
          subtitle: '返回上一層',
          icon: SFIcons.chevronLeft,
          keepOpen: true,
          onTap: () => _menuFolder = FolderPath.parent(path),
        ),
      for (final f in folders)
        MenuEntry(
          FolderPath.name(f),
          icon: SFIcons.folder,
          keepOpen: true,
          more: true,
          onTap: () => _menuFolder = f,
        ),
      for (final l in lists)
        MenuEntry(
          l.name,
          checked: _destination?.id == l.id,
          onTap: () => setState(() => _destination = l),
        ),
      if (path.isNotEmpty && folders.isEmpty && lists.isEmpty)
        const MenuEntry('此資料夾沒有清單', header: true),
    ];
  }

  List<Widget> _mainSlivers(Palette p) {
    final recent = _store.words.where((w) => w.inMyWords).toList()
      ..sort((a, b) => b.addedAt.compareTo(a.addedAt));
    final shown = recent.take(60).toList();
    return [
      Sec(header: '其他加入方式', tour: 'ways', children: addWays(p)),
      // 兩個都是 Pro 功能，免費版各可試用 1 課
      Sec(
        header: '課本專區 (Beta)',
        tour: 'shelf',
        children: [
          RowTile(
            leading: Icon(SFIcons.booksVertical, size: 22, color: p.accent),
            title: '課文書架',
            subtitle: '拍下課文，點任何一個字都能查意思',
            trailing: proLock(p, ProFeature.textbook),
            chevron: true,
            onTap: () => pushOverTabs(context, const BookshelfPage()),
          ),
          RowTile(
            leading: Icon(SFIcons.book, size: 22, color: p.accent),
            title: '課本單字',
            subtitle: '搜尋或投稿課本每一課的單字',
            trailing: proLock(p, ProFeature.bookWords),
            chevron: true,
            onTap: () => pushOverTabs(context, const BookWordsPage()),
          ),
        ],
      ),
      if (shown.isEmpty)
        Sec(
          header: '最近新增',
          children: [NoteRow('尚未新增任何單字。請於上方搜尋，或拍攝課本、講義、螢幕截圖。', font: F.sub)],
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
        final page = LargePage(
          title: '新增',
          search: SearchBox(
            controller: _search,
            focus: _focus,
            hint: '輸入英文單字或中文意思',
            onChanged: (_) => setState(() {}),
            onSubmit: _submit,
            // 墨線圓鈕走 InkPress：按下時只淡內容、外框和底色不動（和 iOS 的 OutlinedPressBox 一樣）
            accessory: MenuBtn(
              expand: false,
              label: _destinationLabel,
              entries: _destinationEntries,
              // iOS：圖示 tray.and.arrow.down；無障礙標籤是「存到：<清單名>」
              button: (open) => InkPress(
                onTap: () {
                  _menuFolder = _destination?.folder ?? '';
                  open();
                },
                label: _destinationLabel,
                radius: searchHeight / 2,
                child: SizedBox(
                  width: searchHeight,
                  height: searchHeight,
                  child: Icon(
                    CupertinoIcons.tray_arrow_down,
                    size: 22,
                    color: p.accent,
                  ),
                ),
              ),
            ),
          ),
          slivers: _query.isEmpty ? _mainSlivers(p) : _suggestionSlivers(p),
        );
        return Stack(
          children: [page, if (reading) const BusyOverlay('正在辨識文字…')],
        );
      },
    );
  }
}
