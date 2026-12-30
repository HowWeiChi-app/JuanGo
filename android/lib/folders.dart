// 清單改名、移到資料夾，以及資料夾的頁面。照 iOS 版 WordsTab「清單改名與資料夾」。

import 'package:flutter/material.dart';

import 'models.dart';
import 'sf_icons.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';
import 'words_tab.dart';

AppStore get _store => AppStore.shared;

/// 清單選單共用的兩項：重新命名、移到資料夾
List<MenuEntry> listEditEntries(BuildContext c, WordList l) => [
  MenuEntry(
    '重新命名',
    icon: SFIcons.pencil,
    onTap: () => promptText(
      c,
      '重新命名清單',
      hint: '清單名稱',
      confirm: '儲存',
      initial: l.name,
      valid: _store.isNewListName,
      onDone: (n) => _store.renameList(l, n),
    ),
  ),
  MenuEntry(
    '移到資料夾',
    icon: SFIcons.folder,
    onTap: () => presentSheet(c, (_) => _MoveToFolderSheet(list: l)),
  ),
];

/// [folder] 是要編輯的資料夾；新資料夾是 null，建在 [parent] 這一層
Future<void> showFolderEditor(
  BuildContext c, {
  String? folder,
  String parent = '',
  ValueChanged<String>? onSave,
}) => presentSheet(c, (_) => _FolderEditor(folder, parent, onSave));

/// 「建立新清單」「建立新資料夾」：最外層和每個資料夾裡都有
class NewItemRows extends StatelessWidget {
  const NewItemRows(this.folder, {super.key});
  final String folder;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    Widget row(String title, IconData icon, VoidCallback onTap) => RowTile(
      leading: Icon(icon, size: 23, color: p.accent),
      title: title,
      titleStyle: ts(F.headline, w: w6, c: p.accent),
      onTap: onTap,
    );
    return Sec(
      children: [
        row(
          '建立新清單',
          SFIcons.plusCircleFill,
          () => promptText(
            context,
            '建立新清單',
            hint: '清單名稱',
            confirm: '建立',
            valid: _store.isNewListName,
            onDone: (n) => _store.createList(n, folder: folder),
          ),
        ),
        row(
          '建立新資料夾',
          SFIcons.folderBadgePlus,
          () => showFolderEditor(context, parent: folder),
        ),
      ],
    );
  }
}

/// 一層裡的資料夾，沒有就什麼都不放
List<Widget> folderSection(String parent) {
  final folders = _store.foldersIn(parent);
  return [
    if (folders.isNotEmpty)
      Sec(
        header: '資料夾',
        children: [for (final f in folders) FolderTileRow(f, key: ValueKey(f))],
      ),
  ];
}

List<MenuEntry> _folderEntries(
  BuildContext c,
  String path, {
  ValueChanged<String>? onRename,
  VoidCallback? onDissolved,
}) => [
  MenuEntry(
    '編輯資料夾',
    icon: SFIcons.pencil,
    onTap: () => showFolderEditor(c, folder: path, onSave: onRename),
  ),
  MenuEntry(
    '移到資料夾',
    icon: SFIcons.folder,
    onTap: () => presentSheet(
      c,
      (_) => _MoveToFolderSheet(folder: path, onMoved: onRename),
    ),
  ),
  MenuEntry(
    '解散資料夾',
    icon: SFIcons.folderBadgeMinus,
    onTap: () => confirmAction(
      c,
      '解散資料夾「${FolderPath.name(path)}」？',
      message: FolderPath.parent(path).isEmpty
          ? '其中的清單與資料夾會移到最外層，單字均會保留。'
          : '其中的清單與資料夾會移到「${FolderPath.name(FolderPath.parent(path))}」，單字均會保留。',
      label: '解散',
      onConfirm: () {
        _store.dissolveFolder(path);
        onDissolved?.call();
      },
    ),
  ),
];

/// 一個清單：點進去看單字，按住出現選單，左滑刪除
class ListTileRow extends StatelessWidget implements RowInset {
  const ListTileRow(this.list, {super.key});
  final WordList list;
  @override
  double get rowInset => 38;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SwipeRow(
      actions: [
        SwipeAction(
          '刪除',
          SFIcons.trash,
          p.againInk,
          () => _store.deleteList(list),
        ),
      ],
      child: Builder(
        builder: (bc) => Tap(
          dim: false,
          onTap: () =>
              pushPage(context, ListWordsPage(route: ListRoute.custom(list))),
          onLongPress: () => showAppMenu(bc, [
            ...listEditEntries(context, list),
            MenuEntry(
              '刪除清單',
              icon: SFIcons.trash,
              destructive: true,
              onTap: () => _store.deleteList(list),
            ),
          ]),
          child: RowTile(
            leading: Icon(
              SFIcons.listBulletRectangle,
              size: 22,
              color: p.accent,
            ),
            title: list.name,
            value: '${_store.wordsIn(list).length}',
            chevron: true,
          ),
        ),
      ),
    );
  }
}

/// 一個資料夾：按住可以編輯、移動或解散
class FolderTileRow extends StatelessWidget implements RowInset {
  const FolderTileRow(this.path, {super.key});
  final String path;
  @override
  double get rowInset => 38;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Builder(
      builder: (bc) => Tap(
        dim: false,
        onTap: () => pushPage(context, FolderPage(path)),
        onLongPress: () => showAppMenu(bc, _folderEntries(context, path)),
        child: RowTile(
          leading: Icon(SFIcons.folderFill, size: 22, color: p.accent),
          title: FolderPath.name(path),
          value: '${_store.folderCount(path)}',
          chevron: true,
        ),
      ),
    );
  }
}

class FolderPage extends StatefulWidget {
  const FolderPage(this.path, {super.key});
  final String path;
  @override
  State<FolderPage> createState() => _FolderPageState();
}

class _FolderPageState extends State<FolderPage> {
  late String _path = widget.path;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _store,
    builder: (context, _) {
      final inside = _store.listsInFolder(_path);
      return NavPage(
        title: FolderPath.name(_path),
        large: true,
        actions: [
          Builder(
            builder: (bc) => CircleBtn(
              icon: SFIcons.ellipsisCircle,
              color: Palette.of(bc).accent,
              label: '資料夾選項',
              onTap: () => showAppMenu(
                bc,
                _folderEntries(
                  context,
                  _path,
                  onRename: (n) => setState(() => _path = n),
                  onDissolved: () => Navigator.of(context).pop(),
                ),
              ),
            ),
          ),
        ],
        slivers: [
          NewItemRows(_path),
          ...folderSection(_path),
          if (_store.folderCount(_path) == 0)
            const SliverToBoxAdapter(
              child: EmptyState('資料夾內尚無內容', icon: SFIcons.tray),
            ),
          if (inside.isNotEmpty)
            Sec(
              header: '清單',
              children: [
                for (final l in inside) ListTileRow(l, key: ValueKey(l.id)),
              ],
            ),
        ],
      );
    },
  );
}

/// 把清單或資料夾搬到別的資料夾
class _MoveToFolderSheet extends StatelessWidget {
  const _MoveToFolderSheet({this.list, this.folder, this.onMoved});
  final WordList? list;
  final String? folder;

  /// 資料夾搬完後的新路徑
  final ValueChanged<String>? onMoved;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final moving = folder;
    final here = moving == null ? list!.folder : FolderPath.parent(moving);
    void move(String to) {
      if (moving == null) {
        _store.moveToFolder(list!, to);
      } else if (to != here) {
        final path = FolderPath.join(to, FolderPath.name(moving));
        if (to.isNotEmpty) _store.createFolder(to);
        _store.moveFolder(moving, path);
        onMoved?.call(path);
      }
      Navigator.of(context).pop();
    }

    Widget row(String title, String to) {
      // 那一層已經有同名的資料夾
      final blocked =
          to != here && moving != null && !_store.canMoveFolder(moving, to);
      return Opacity(
        opacity: blocked ? .5 : 1,
        child: Padding(
          padding: EdgeInsets.only(
            left: to.isEmpty ? 0 : FolderPath.depth(to) * 22.0,
          ),
          child: RowTile(
            leading: Icon(
              to.isEmpty ? SFIcons.tray : SFIcons.folderFill,
              size: 22,
              color: p.accent,
            ),
            title: title,
            subtitle: blocked ? '已有同名資料夾' : null,
            trailing: to == here
                ? Icon(SFIcons.checkmark, size: 20, color: p.accent)
                : null,
            onTap: blocked ? null : () => move(to),
          ),
        ),
      );
    }

    // 新資料夾建在目前這一層
    String created(String n) => FolderPath.join(here, FolderPath.clean(n));
    return NavPage(
      title: '移到資料夾',
      large: true,
      close: true,
      slivers: [
        Sec(
          children: [
            RowTile(
              leading: Icon(SFIcons.plusCircleFill, size: 23, color: p.accent),
              title: '建立新資料夾',
              titleStyle: ts(F.headline, w: w6, c: p.accent),
              onTap: () => promptText(
                context,
                '建立新資料夾',
                hint: '資料夾名稱',
                confirm: '建立',
                valid: (n) =>
                    FolderPath.clean(n).isNotEmpty &&
                    !_store.folderNames.contains(created(n)),
                onDone: (n) => move(created(n)),
              ),
            ),
          ],
        ),
        Sec(
          children: [
            row('不放入資料夾', ''),
            // 不能搬進自己裡面，所以自己和下層都不列
            for (final f in _store.folderNames)
              if (moving == null || !FolderPath.contains(moving, f))
                row(FolderPath.name(f), f),
          ],
        ),
      ],
    );
  }
}

/// 建立資料夾，或改它的名字和裡面的清單
class _FolderEditor extends StatefulWidget {
  const _FolderEditor(this.folder, this.parent, this.onSave);
  final String? folder;
  final String parent;
  final ValueChanged<String>? onSave;
  @override
  State<_FolderEditor> createState() => _FolderEditorState();
}

class _FolderEditorState extends State<_FolderEditor> {
  late final _name = TextEditingController(
    text: FolderPath.name(widget.folder ?? ''),
  );
  late final _picked = widget.folder == null
      ? <int>{}
      : _store.listsInFolder(widget.folder!).map((l) => l.id).toSet();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final folder = widget.folder;
    final up = folder == null ? widget.parent : FolderPath.parent(folder);
    final name = FolderPath.clean(_name.text);
    final path = FolderPath.join(up, name);
    final taken =
        name.isNotEmpty && path != folder && _store.folderNames.contains(path);
    return NavPage(
      title: widget.folder == null ? '新資料夾' : '編輯資料夾',
      large: true,
      close: true,
      actions: [
        if (name.isNotEmpty && !taken)
          CircleBtn(
            icon: SFIcons.checkmark,
            label: '儲存',
            color: p.accent,
            onTap: () {
              _store.saveFolder(folder, path, _picked);
              widget.onSave?.call(path);
              Navigator.of(context).pop();
            },
          ),
      ],
      slivers: [
        Sec(
          footer: taken
              ? '這裡已有同名資料夾。'
              : up.isEmpty
              ? null
              : '位置：${FolderPath.display(up)}',
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _name,
                style: ts(F.body, c: p.ink),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  border: InputBorder.none,
                  hintText: '資料夾名稱',
                  hintStyle: ts(F.body, c: p.hint),
                ),
              ),
            ),
          ],
        ),
        if (_store.lists.isNotEmpty)
          Sec(
            header: '放入的清單',
            children: [
              for (final l in _store.lists)
                RowTile(
                  leading: Icon(
                    _picked.contains(l.id)
                        ? SFIcons.checkmarkCircleFill
                        : SFIcons.circle,
                    size: 22,
                    color: _picked.contains(l.id) ? p.accent : p.sec,
                  ),
                  title: l.name,
                  subtitle: l.folder.isNotEmpty && l.folder != widget.folder
                      ? '目前在「${FolderPath.display(l.folder)}」'
                      : null,
                  onTap: () => setState(
                    () => _picked.contains(l.id)
                        ? _picked.remove(l.id)
                        : _picked.add(l.id),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
