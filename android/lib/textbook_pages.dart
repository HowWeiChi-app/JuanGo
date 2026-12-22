// 課文書架的畫面：書架、書（課的清單）、閱讀、單字表頁、點字小卡片、這課的生字。排版和文字照 iOS 版 TextbookViews.swift。
// Android 做不到的不放：Apple Intelligence 的修正和找文法（說明也不顯示）。

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfx/pdfx.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ink.dart';
import 'ai_translate.dart';
import 'book_words.dart';
import 'cloud.dart';
import 'dictionary.dart';
import 'models.dart';
import 'pro.dart';
import 'services.dart';
import 'settings.dart';
import 'sheets.dart';
import 'store.dart';
import 'study_flow.dart';
import 'lesson_scan.dart';
import 'sense_views.dart';
import 'textbook.dart';
import 'textbook_structure.dart';
import 'theme.dart';
import 'widgets.dart';
import 'word_quota.dart';
import 'word_translator.dart';
import 'squircle.dart';
import 'sf_icons.dart';

Shelf get _shelf => Shelf.shared;

void _paywall(BuildContext c) => unawaited(presentFull(c, const ProPaywall()));

/// 單字表的種類和文法句子的顏色：課文、圖例和清單都用同一套
class TBStyle {
  static Color color(Palette p, String kind) => switch (kind) {
    'general' => p.hsnuSky,
    'phrase' => p.hsnuMagenta,
    'grammar' => p.knowInk,
    _ => p.accent,
  };

  static Color grammarFill(Palette p) => p.markFill;
}

// MARK: 書架

/// 新增書籍：課文書架和字庫「課文」右上角的「＋」共用
void addShelfBook(BuildContext context) =>
    Shelf.shared.canAddBook ? _editBook(context, null) : _paywall(context);

/// 課文書架：掃描的課本，像電子書一樣讀。Pro 功能；免費帳號可以試用 1 課（最多 3 頁）
/// 字庫的「課文」分段：課文書架的書用封面排成格狀（同書架頁的格子），底下一行版權小字（照 iOS 的 ShelfCovers）
List<Widget> bookshelfCoverSlivers(BuildContext context) {
  final p = Palette.of(context);
  final books = _shelf.liveBooks;
  return [
    if (books.isNotEmpty)
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: pageX),
        sliver: SliverGrid(
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 200,
            mainAxisSpacing: 18,
            crossAxisSpacing: 14,
            // 字放大時書名那幾行會變高
            childAspectRatio: 0.55 / (1 + (textGrow(context) - 1) * .4),
          ),
          delegate: SliverChildBuilderDelegate(
            (c, i) => _BookCover(books[i]),
            childCount: books.length,
          ),
        ),
      ),
    SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(30, 8, 30, 24),
        child: Text('課文受著作權保護，僅供本人閱讀，無法分享或匯出。', style: ts(F.foot, c: p.sec)),
      ),
    ),
  ];
}

class BookshelfPage extends StatefulWidget {
  const BookshelfPage({super.key});
  @override
  State<BookshelfPage> createState() => _BookshelfPageState();
}

class _BookshelfPageState extends State<BookshelfPage> {
  @override
  void initState() {
    super.initState();
    unawaited(_shelf.load().then((_) => _shelf.sync(quiet: true)));
  }

  void _add() => addShelfBook(context);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _shelf,
    builder: (context, _) {
      final p = Palette.of(context);
      final books = _shelf.liveBooks;
      return NavPage(
        title: '課文書架 (Beta)',
        large: true,
        // iOS：「+」和「…」在同一顆膠囊裡
        actions: [
          OwnBar(
            children: [
              Tap(
                dim: false,
                label: '新增書',
                onTap: _add,
                child: Center(
                  child: Icon(SFIcons.plus, size: 22, color: p.accent),
                ),
              ),
              if (Cloud.shared.signedIn)
                MenuBtn(
                  label: '更多',
                  entries: () => [
                    MenuEntry(
                      '立即同步',
                      icon: SFIcons.arrow2Circlepath,
                      onTap: () => unawaited(_shelf.sync()),
                    ),
                  ],
                  child: Center(
                    child: Icon(SFIcons.ellipsis, size: 22, color: p.accent),
                  ),
                ),
            ],
          ),
        ],
        slivers: [
          if (_shelf.syncMessage != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: CardBox(
                  padding: 12,
                  radius: Radii.md,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        SFIcons.exclamationmarkIcloud,
                        size: 18,
                        color: p.sec,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _shelf.syncMessage!,
                          style: ts(F.foot, c: p.sec),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (books.isEmpty)
            SliverToBoxAdapter(
              child: Column(
                children: [
                  const EmptyState(
                    '書架目前沒有書籍',
                    icon: SFIcons.booksVertical,
                    message: '拍攝課本、講義或補充閱讀，整理為可點字查詢的電子書。',
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: PrimaryButton(label: '新增第一本書', onTap: _add),
                  ),
                ],
              ),
            )
          else
            // iOS 的書架是清單（書名、科目・課數、箭頭），長按改名或刪除；字庫的書封格子另外用 bookshelfCoverSlivers
            Sec(
              children: [
                for (final b in books)
                  Builder(
                    builder: (c) => Tap(
                      dim: false,
                      onTap: () => pushOverTabs(c, BookPage(bookId: b.id)),
                      onLongPress: () => showAppMenu(c, [
                        MenuEntry(
                          '編輯書名',
                          icon: SFIcons.pencil,
                          onTap: () => _editBook(c, b.id),
                        ),
                        MenuEntry(
                          '刪除此書',
                          icon: SFIcons.trash,
                          destructive: true,
                          onTap: () => unawaited(
                            confirmAction(
                              c,
                              '刪除「${b.title}」？',
                              message: '所有裝置上的此書都將刪除，且無法復原。',
                              label: '刪除此書與所有課次',
                              onConfirm: () => _shelf.deleteBook(b.id),
                            ),
                          ),
                        ),
                      ]),
                      child: RowTile(
                        title: b.title,
                        titleStyle: ts(F.headline, w: w6),
                        subtitle: [
                          ?b.subject,
                          '${_shelf.lessonsIn(b.id).length} 課',
                        ].join('・'),
                        chevron: true,
                      ),
                    ),
                  ),
              ],
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              child: _footer(p),
            ),
          ),
        ],
      );
    },
  );

  Widget _footer(Palette p) {
    final lines = <(String, Color?)>[
      // 快滿了才提醒；其他說明和 iOS 一樣只留一句
      if (_shelf.isPro && _shelf.pageCount >= Shelf.warnPages)
        (
          '已用 ${_shelf.pageCount} / ${Shelf.proPages} 頁，即將達到上限，建議刪除已讀完的課程。',
          p.againInk,
        ),
      ('課文受著作權保護，書架僅供本人閱覽，無法分享或匯出。', null),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (text, color) in lines)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(text, style: ts(F.foot, c: color ?? p.sec)),
          ),
      ],
    );
  }
}

class _BookCover extends StatelessWidget {
  const _BookCover(this.book);
  final TBBook book;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final lessons = _shelf.lessonsIn(book.id);
    final last = lessons.isEmpty
        ? null
        : lessons.reduce((a, b) => a.updatedAt.isAfter(b.updatedAt) ? a : b);
    return Tap(
      label: book.title,
      onTap: () => pushOverTabs(context, BookPage(bookId: book.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 3 / 4,
            child: Container(
              // iOS 的書封：主題色淡底，沒有墨線和陰影
              decoration: ShapeDecoration(
                color: p.accent.withValues(alpha: .18),
                shape: inkShape(Radii.section),
              ),
              alignment: Alignment.center,
              padding: const EdgeInsets.all(12),
              child: Text(
                book.title,
                textAlign: TextAlign.center,
                style: ts(F.title3, w: w7, c: p.accent),
              ),
            ),
          ),
          const SizedBox(height: 6),
          // iOS 的書名、科目・課數那一塊往內縮 3 pt（貼著書封的邊）
          Padding(
            padding: const EdgeInsets.only(left: 3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Text(
                  book.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ts(F.headline, w: w6),
                ),
                Text(
                  [?book.subject, '${lessons.length} 課'].join('・'),
                  style: ts(F.cap, c: p.sec),
                ),
                if (last != null)
                  Text(
                    '讀到 ${last.title} 第 ${last.lastReadPage + 1} 頁',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(F.cap, c: p.sec),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 新增書，或改書名和科目
void _editBook(BuildContext c, String? bookId) =>
    unawaited(presentSheet(c, (_) => _BookEditor(bookId), height: 330));

class _BookEditor extends StatefulWidget {
  const _BookEditor(this.bookId);
  final String? bookId;
  @override
  State<_BookEditor> createState() => _BookEditorState();
}

class _BookEditorState extends State<_BookEditor> {
  late final _title = TextEditingController(
    text: _shelf.book(widget.bookId ?? '')?.title ?? '',
  );
  late final _subject = TextEditingController(
    text: _shelf.book(widget.bookId ?? '')?.subject ?? '',
  );

  @override
  void dispose() {
    _title.dispose();
    _subject.dispose();
    super.dispose();
  }

  void _save() {
    final t = _title.text.trim(), s = _subject.text.trim();
    if (t.isEmpty) return;
    if (widget.bookId == null) {
      _shelf.addBook(t, s);
    } else {
      _shelf.updateBook(widget.bookId!, t, s);
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    // 墨線輸入框：外框交給 inkDecoration，TextField 本身不畫底
    Widget field(
      TextEditingController c,
      String hint, {
      bool autofocus = false,
      ValueChanged<String>? onChanged,
    }) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: inkDecoration(p, radius: Radii.md),
      child: TextField(
        controller: c,
        autofocus: autofocus,
        style: ts(F.body, c: p.ink),
        onChanged: onChanged,
        decoration: InputDecoration(
          border: InputBorder.none,
          hintText: hint,
          hintStyle: ts(F.body, c: p.hint),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleBtn(
                icon: SFIcons.xmark,
                label: '取消',
                onTap: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: Text(
                  widget.bookId == null ? '新增書' : '編輯書',
                  textAlign: TextAlign.center,
                  style: ts(F.headline, w: w6),
                ),
              ),
              if (_title.text.trim().isEmpty)
                const SizedBox(width: 36)
              else
                CircleBtn(
                  icon: SFIcons.checkmark,
                  label: '儲存',
                  color: p.accent,
                  onTap: _save,
                ),
            ],
          ),
          const SizedBox(height: 14),
          field(_title, '書名，例如「龍騰 B3」', onChanged: (_) => setState(() {})),
          const SizedBox(height: 10),
          field(_subject, '科目，選填'),
        ],
      ),
    );
  }
}

// MARK: 書（課的清單）

class BookPage extends StatelessWidget {
  const BookPage({super.key, required this.bookId});
  final String bookId;

  void _newLesson(BuildContext c, int count) {
    if (!_shelf.canAddLesson) return _paywall(c);
    unawaited(
      promptText(
        c,
        '新增一課',
        hint: '例如 Lesson 3',
        message: '留白時，將以拍攝頁面上的標題自動命名。標題可於日後修改。',
        initial: '第 ${count + 1} 課',
        confirm: '新增',
        valid: (_) => true,
        onDone: (t) {
          final name = t.trim();
          pushOverTabs(
            c,
            LessonReaderPage(
              lessonId: _shelf
                  .addLesson(bookId, name.isEmpty ? Shelf.untitledLesson : name)
                  .id,
            ),
          );
        },
      ),
    );
  }

  void _rename(BuildContext c, TBLesson l) => unawaited(
    promptText(
      c,
      '重新命名',
      hint: '例如 Lesson 3',
      message: '標題可於日後修改。',
      initial: l.title,
      confirm: '儲存',
      valid: (t) => t.trim().isNotEmpty,
      onDone: (t) => _shelf.renameLesson(l.id, t.trim()),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _shelf,
    builder: (context, _) {
      final p = Palette.of(context);
      final lessons = _shelf.lessonsIn(bookId);
      return NavPage(
        title: _shelf.book(bookId)?.title ?? '',
        large: true,
        actions: [
          MenuBtn(
            label: '更多',
            entries: () => [
              MenuEntry(
                '編輯書名',
                icon: SFIcons.pencil,
                onTap: () => _editBook(context, bookId),
              ),
              MenuEntry(
                '刪除此書',
                icon: SFIcons.trash,
                destructive: true,
                onTap: () => confirmAction(
                  context,
                  '刪除「${_shelf.book(bookId)?.title ?? ''}」？',
                  message: '所有裝置上的此書都將刪除，且無法復原。',
                  label: '刪除此書與所有課次',
                  onConfirm: () {
                    _shelf.deleteBook(bookId);
                    Navigator.of(context).maybePop();
                  },
                ),
              ),
            ],
            button: (t) =>
                CircleBtn(icon: SFIcons.ellipsis, size: 44, onTap: t),
          ),
        ],
        slivers: [
          Sec(
            footer: _shelf.isPro ? null : '免費版可建 1 課，最多 3 頁。',
            children: [
              for (final l in lessons)
                SwipeRow(
                  actions: [
                    SwipeAction(
                      '刪除',
                      SFIcons.trash,
                      p.destructive,
                      () => _shelf.deleteLesson(l.id),
                    ),
                  ],
                  child: Builder(
                    builder: (c) => Tap(
                      dim: false,
                      onTap: () => pushOverTabs(
                        context,
                        LessonReaderPage(lessonId: l.id),
                      ),
                      onLongPress: () => showAppMenu(c, [
                        MenuEntry(
                          '重新命名',
                          icon: SFIcons.pencil,
                          onTap: () => _rename(context, l),
                        ),
                        MenuEntry(
                          '刪除',
                          icon: SFIcons.trash,
                          destructive: true,
                          onTap: () => _shelf.deleteLesson(l.id),
                        ),
                      ]),
                      child: RowTile(
                        title: l.title,
                        titleStyle: ts(F.headline, w: w6),
                        subtitle: _subtitle(l),
                        chevron: true,
                      ),
                    ),
                  ),
                ),
              RowTile(
                leading: Icon(
                  _shelf.canAddLesson ? SFIcons.plus : SFIcons.lockFill,
                  size: 22,
                  color: p.accent,
                ),
                title: '新增一課',
                titleColor: p.accent,
                onTap: () => _newLesson(context, lessons.length),
              ),
            ],
          ),
        ],
      );
    },
  );

  String _subtitle(TBLesson l) {
    final n = _shelf.pagesIn(l.id).length;
    return n == 0 ? '尚無頁面' : '$n 頁・已讀至第 ${min(l.lastReadPage, n - 1) + 1} 頁';
  }
}

// MARK: 閱讀一課

class LessonReaderPage extends StatefulWidget {
  const LessonReaderPage({super.key, required this.lessonId});
  final String lessonId;
  @override
  State<LessonReaderPage> createState() => _LessonReaderPageState();
}

class _LessonReaderPageState extends State<LessonReaderPage> {
  late final PageController _pager;
  int _index = 0;
  bool _levels = false;
  double _scale = 1.15;
  (int, int)? _progress;

  @override
  void initState() {
    super.initState();
    final n = _shelf.pagesIn(widget.lessonId).length;
    _index = min(
      _shelf.lesson(widget.lessonId)?.lastReadPage ?? 0,
      max(0, n - 1),
    );
    _pager = PageController(initialPage: _index);
    unawaited(_shelf.markGrammar(widget.lessonId));
    // 字級和大考顏色是整個書架共用的設定，跟 iOS 的 textbook.scale／textbook.levels 一樣
    unawaited(
      SharedPreferences.getInstance().then((prefs) {
        if (!mounted) return;
        setState(() {
          _scale = prefs.getDouble('textbook.scale') ?? _scale;
          _levels = prefs.getBool('textbook.levels') ?? _levels;
        });
      }),
    );
  }

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  void _setScale(double v) {
    setState(() => _scale = v);
    unawaited(
      SharedPreferences.getInstance().then(
        (p) => p.setDouble('textbook.scale', v),
      ),
    );
  }

  void _setLevels(bool v) {
    setState(() => _levels = v);
    unawaited(
      SharedPreferences.getInstance().then(
        (p) => p.setBool('textbook.levels', v),
      ),
    );
  }

  /// 還有頁數才打開匯入
  void _start(Future<void> Function() open) =>
      _shelf.pagesLeft > 0 ? unawaited(open()) : _paywall(context);

  /// 拍照：ML Kit 文件掃描，自動裁切、拉正，一次可以拍好幾頁
  Future<void> _camera() async {
    final scanner = DocumentScanner(
      options: DocumentScannerOptions(
        pageLimit: min(_shelf.pagesLeft, 20),
        isGalleryImport: false,
        documentFormats: const {DocumentFormat.jpeg},
      ),
    );
    try {
      final r = await scanner.scanDocument();
      await _add(r.images ?? const <String>[]);
    } catch (_) {
      // 使用者按取消也會丟例外，不用提示
    } finally {
      await scanner.close();
    }
  }

  Future<void> _photos() async {
    final r = await FilePicker.pickFiles(type: FileType.image);
    await _add([for (final f in r.take(20)) ?f.path]);
  }

  /// PDF 每頁畫成長邊約 2000 px 的圖片（最多 30 頁），跟 iOS 的 PDFPages 一樣
  Future<void> _files() async {
    final r = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'heic'],
    );
    final paths = <String>[];
    for (final f in r) {
      final path = f.path;
      if (path == null) continue;
      if (path.toLowerCase().endsWith('.pdf')) {
        paths.addAll(await _pdfPages(path));
      } else {
        paths.add(path);
      }
    }
    await _add(paths);
  }

  static Future<List<String>> _pdfPages(String path) async {
    final out = <String>[];
    try {
      final doc = await PdfDocument.openFile(path);
      try {
        final dir = (await getTemporaryDirectory()).path;
        for (var i = 1; i <= min(doc.pagesCount, 30); i++) {
          final page = await doc.getPage(i);
          try {
            final k = 2000 / max(max(page.width, page.height), 1);
            final image = await page.render(
              width: page.width * k,
              height: page.height * k,
              format: PdfPageImageFormat.jpeg,
              backgroundColor: '#FFFFFF',
              quality: 90,
            );
            if (image == null) continue;
            final f = File(
              '$dir/textbook_pdf_${DateTime.now().microsecondsSinceEpoch}_$i.jpg',
            );
            await f.writeAsBytes(image.bytes, flush: true);
            out.add(f.path);
          } finally {
            await page.close();
          }
        }
      } finally {
        await doc.close();
      }
    } catch (_) {}
    return out;
  }

  Future<void> _add(List<String> paths) async {
    if (paths.isEmpty || !mounted) return;
    final before = _shelf.pagesIn(widget.lessonId).length;
    final added = await PageImporter.add(paths, widget.lessonId, (d, t) {
      if (mounted) setState(() => _progress = (d, t));
    });
    if (!mounted) return;
    setState(() => _progress = null);
    if (added > 0) {
      setState(() => _index = before);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _pager.hasClients ? _pager.jumpToPage(before) : null,
      );
    }
    if (added < paths.length && mounted) {
      _shelf.isPro
          ? await showAlert(context, '已達 ${Shelf.proPages} 頁上限，僅加入 $added 頁。')
          : _paywall(context);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _shelf,
    builder: (context, _) {
      final p = Palette.of(context);
      final pages = _shelf.pagesIn(widget.lessonId);
      if (_index > pages.length) _index = pages.length;
      final body = pages.isEmpty
          ? ListView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              children: [
                const EmptyState(
                  '本課尚無頁面',
                  icon: SFIcons.docViewfinder,
                  message: '請拍攝課文與單字表。可一次拍攝多頁，App 會自動裁切、校正並整理為電子版。',
                ),
                PrimaryButton(
                  label: '拍照',
                  icon: SFIcons.viewfinder,
                  onTap: () => _start(_camera),
                ),
                const SizedBox(height: 10),
                PillButton(
                  label: '從相簿選取照片',
                  icon: SFIcons.photoStack,
                  onTap: () => _start(_photos),
                ),
                const SizedBox(height: 10),
                PillButton(
                  label: '匯入 PDF 或圖片檔',
                  icon: SFIcons.doc,
                  onTap: () => _start(_files),
                ),
              ],
            )
          : PageView.builder(
              controller: _pager,
              itemCount: pages.length + 1,
              onPageChanged: (i) {
                setState(() => _index = i);
                if (i < pages.length) _shelf.setLastRead(widget.lessonId, i);
              },
              itemBuilder: (c, i) => i < pages.length
                  ? _PageReader(
                      pageId: pages[i].id,
                      lessonId: widget.lessonId,
                      scale: _scale,
                      levels: _levels,
                    )
                  : _LessonWords(lessonId: widget.lessonId),
            );
      return Stack(
        children: [
          NavPage(
            // iOS 的 columnTitle：課名在上，「第 X / N 頁」在下
            titleWidget: _titleBlock(
              p,
              _shelf.lesson(widget.lessonId)?.title ?? '',
              pages,
            ),
            actions: [
              MenuBtn(
                label: '更多',
                entries: () => [
                  const MenuEntry('字級', header: true),
                  MenuEntry(
                    '放大字',
                    icon: Icons.text_increase_rounded,
                    onTap: () => _setScale(min(2.0, _scale + .1)),
                  ),
                  MenuEntry(
                    '縮小字',
                    icon: Icons.text_decrease_rounded,
                    onTap: () => _setScale(max(.8, _scale - .1)),
                  ),
                  MenuEntry(
                    '顯示大考等級顏色',
                    checked: _levels,
                    onTap: () => _setLevels(!_levels),
                  ),
                  const MenuEntry('新增頁面', header: true),
                  MenuEntry(
                    '拍照',
                    icon: SFIcons.viewfinder,
                    onTap: () => _start(_camera),
                  ),
                  MenuEntry(
                    '從相簿選取照片',
                    icon: SFIcons.photoStack,
                    onTap: () => _start(_photos),
                  ),
                  MenuEntry(
                    '匯入 PDF 或圖片檔',
                    icon: SFIcons.doc,
                    onTap: () => _start(_files),
                  ),
                  MenuEntry(
                    '重新命名此課',
                    icon: SFIcons.pencil,
                    onTap: () => promptText(
                      context,
                      '重新命名',
                      hint: '課名',
                      initial: _shelf.lesson(widget.lessonId)?.title ?? '',
                      confirm: '儲存',
                      valid: (t) => t.trim().isNotEmpty,
                      onDone: (t) =>
                          _shelf.renameLesson(widget.lessonId, t.trim()),
                    ),
                  ),
                  if (_index < pages.length)
                    MenuEntry(
                      '刪除此頁',
                      icon: SFIcons.trash,
                      destructive: true,
                      onTap: () {
                        _shelf.deletePage(pages[_index].id);
                        setState(() => _index = max(0, _index - 1));
                      },
                    ),
                ],
                button: (t) =>
                    CircleBtn(icon: SFIcons.ellipsis, size: 44, onTap: t),
              ),
            ],
            slivers: [
              SliverFillRemaining(
                hasScrollBody: true,
                // 底部按鈕上緣淡出，課文不會被硬切
                child: pages.isEmpty ? body : BottomFade(top: 14, child: body),
              ),
            ],
            bottom: pages.isEmpty ? null : _bottomBar(p, pages),
          ),
          if (_progress != null)
            BusyOverlay('正在整理第 ${_progress!.$1} / ${_progress!.$2} 頁…'),
        ],
      );
    },
  );

  /// iOS 的 columnTitle：課名，底下是「第 X / N 頁」（單字表會加「・單字表」）或「這課的生字」
  Widget _titleBlock(Palette p, String title, List<TBPage> pages) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: ts(F.headline, w: w6),
      ),
      if (pages.isNotEmpty)
        Text(
          _pageLabel(pages),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: ts(F.cap, c: p.sec),
        ),
    ],
  );

  String _pageLabel(List<TBPage> pages) => _index < pages.length
      ? '第 ${_index + 1} / ${pages.length} 頁${pages[_index].content.isVocab ? '・單字表' : ''}'
      : '本課生字';

  /// 從生字頁按「回到課文」要回到的那一頁
  int _lastPage = 0;

  void _goTo(int i) => unawaited(
    _pager.animateToPage(
      i,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    ),
  );

  /// 底部：本課生字、文法重點；這頁有待確認的修正時，上面靠右多一顆「全部接受」
  Widget _bottomBar(Palette p, List<TBPage> pages) {
    final onPage = _index < pages.length;
    if (onPage) _lastPage = _index;
    final pending = onPage ? pages[_index].pending.length : 0;
    final words = _shelf
        .lessonWords(widget.lessonId)
        .where(
          (w) =>
              w.kind != 'bold' && !(LessonScan.markWords && w.kind == 'dict'),
        )
        .length;
    final points = _shelf.grammarPoints(widget.lessonId).length;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (pending > 0) ...[
              PillButton(
                label: '全部接受 $pending 個修正',
                height: 36,
                onTap: () => _shelf.acceptAll(pages[_index].id),
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                Expanded(
                  child: PillButton(
                    label: !onPage
                        ? '回到課文'
                        : (words > 0 ? '本課生字 $words' : '本課生字'),
                    icon: onPage ? SFIcons.bookClosedFill : SFIcons.book,
                    height: 46,
                    width: double.infinity,
                    onTap: () => _goTo(
                      onPage ? pages.length : min(_lastPage, pages.length - 1),
                    ),
                  ),
                ),
                // 課本單字表沒有列文法就不放空的按鈕
                if (points > 0) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: PillButton(
                      label: '文法重點 $points',
                      icon: SFIcons.checklist,
                      height: 46,
                      width: double.infinity,
                      onTap: () => presentSheet(
                        context,
                        (_) => _LessonGrammar(
                          lessonId: widget.lessonId,
                          onPage: _goTo,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 整課的文法重點：每個重點、課本的說明，和課文裡用到它的句子（點句子跳到那一頁）
class _LessonGrammar extends StatelessWidget {
  const _LessonGrammar({required this.lessonId, required this.onPage});
  final String lessonId;
  final void Function(int) onPage;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final points = _shelf.grammarPoints(lessonId);
    final pages = _shelf.pagesIn(lessonId);
    return NavPage(
      title: '本課文法重點',
      done: true,
      slivers: [
        if (points.isEmpty)
          const SliverToBoxAdapter(
            child: EmptyState(
              '本課尚無文法重點',
              icon: SFIcons.booksVertical,
              message: '課文中未找到常見句型。拍攝課本印有「文法重點」的單字表頁後，App 會依課本所列重點標示句子。',
            ),
          ),
        for (final g in points)
          Sec(
            header: g.title,
            children: [
              if (g.note case final note? when note.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Text(note, style: ts(F.sub, c: p.sec)),
                ),
              ...switch ([
                for (final (i, page) in pages.indexed)
                  for (final m in _shelf.lessonMarks(page).grammar)
                    if (m.g == g.title)
                      RowTile(
                        titleWidget: Text(
                          page.sentence(m.p, m.s),
                          style: ts(F.body, c: p.ink),
                        ),
                        subtitle:
                            '第 ${i + 1} 頁${m.why == null || m.why!.isEmpty ? '' : '・用到：${m.why}'}',
                        chevron: true,
                        onTap: () {
                          Navigator.of(context).pop();
                          onPage(i);
                        },
                      ),
              ]) {
                [] => [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Text('課文中未找到使用此文法的句子。', style: ts(F.foot, c: p.sec)),
                  ),
                ],
                final rows => rows,
              },
            ],
          ),
      ],
    );
  }
}

// MARK: 一頁

class _PageReader extends StatefulWidget {
  const _PageReader({
    required this.pageId,
    required this.lessonId,
    required this.scale,
    required this.levels,
  });
  final String pageId, lessonId;
  final bool levels;
  final double scale;
  @override
  State<_PageReader> createState() => _PageReaderState();
}

class _PageReaderState extends State<_PageReader> {
  final _recognizers = <TapGestureRecognizer>[];

  void _clear() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  static Color _levelColor(Palette p, String? lv) =>
      switch (int.tryParse(lv ?? '')) {
        1 || 2 => p.knowInk,
        3 || 4 => p.hsnuSky,
        5 || 6 => p.hsnuMagenta,
        _ => p.ink,
      };

  double get _fontSize => F.body * widget.scale;

  /// 長按一段（照 iOS 的 appContextMenu）：聽其中一句、這段的格式、刪除這一段、翻譯這段
  void _paragraphMenu(BuildContext c, TBPage page, int pi) => unawaited(
    showAppMenu(c, [
      for (var s = 0; s < page.content.paragraphs[pi].sentences.length; s++)
        if (page.sentence(pi, s) case final text)
          MenuEntry(
            '聽：${text.length > 28 ? '${text.substring(0, 28)}…' : text}',
            icon: SFIcons.speakerWave2Fill,
            onTap: () => Speech.say(text),
          ),
      const MenuEntry('此段格式', header: true),
      for (final (name, style) in const [
        ('標題', 'title'),
        ('副標題', 'subtitle'),
        ('內文', ''),
      ])
        MenuEntry(
          name,
          checked: (page.content.paragraphs[pi].style ?? '') == style,
          onTap: () =>
              _shelf.setStyle(page.id, pi, style.isEmpty ? null : style),
        ),
      MenuEntry(
        '刪除此段',
        icon: SFIcons.trash,
        destructive: true,
        onTap: () => _shelf.deleteParagraph(page.id, pi),
      ),
      MenuEntry(
        '翻譯這段',
        icon: SFIcons.translate,
        onTap: () => unawaited(
          presentSheet<void>(
            c,
            (_) => _ParagraphTranslation(
              [
                for (
                  var s = 0;
                  s < page.content.paragraphs[pi].sentences.length;
                  s++
                )
                  page.sentence(pi, s),
              ].join(' '),
            ),
            height: 420,
            expandable: true,
          ),
        ),
      ),
    ]),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppStore.shared,
    builder: (context, _) {
      final page = _shelf.page(widget.pageId);
      if (page == null) return const SizedBox.shrink();
      final saved = AppStore.shared.words
          .where((w) => w.inMyWords)
          .map((w) => w.term)
          .toSet();
      return ListView(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
        children: [
          if (page.content.isVocab)
            _VocabPageView(page: page, fontSize: _fontSize, saved: saved)
          else
            ..._textPage(Palette.of(context), page, saved),
        ],
      );
    },
  );

  List<Widget> _textPage(Palette p, TBPage page, Set<String> saved) {
    _clear();
    final index = _shelf.index(widget.lessonId);
    final found = _shelf.lessonMarks(page);
    final marks = found.grammar;
    final grammar = {for (final m in marks) '${m.p}-${m.s}'};
    return [
      if (page.content.isEmpty)
        Text('本頁未辨識到英文，建議刪除後重新拍攝。', style: ts(F.body, c: p.sec)),
      _legend(
        p,
        found.kinds.values.toSet(),
        found.phrase.isNotEmpty,
        marks.isNotEmpty,
      ),
      for (final (pi, para) in page.content.paragraphs.indexed)
        Padding(
          padding: EdgeInsets.only(
            bottom: 18,
            top: para.style == 'subtitle' && pi > 0 ? 6 : 0,
          ),
          child: Builder(
            builder: (c) => GestureDetector(
              onLongPress: () => _paragraphMenu(c, page, pi),
              child: Semantics(
                header: para.style != null,
                child: _paragraph(p, page, pi, saved, found, grammar),
              ),
            ),
          ),
        ),
      if (marks.isNotEmpty) _grammarList(p, page, marks, index, found.scanned),
    ];
  }

  /// 這頁用到的顏色是什麼意思
  Widget _legend(Palette p, Set<String> kinds, bool phrase, bool grammar) {
    final items = [
      for (final k in const ['word', 'general', 'key'])
        if (kinds.contains(k)) (k, LessonIndex.kindName(k)),
      if (phrase) ('phrase', '片語'),
      if (grammar) ('grammar', '文法重點'),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Semantics(
        container: true,
        child: Wrap(
          spacing: 12,
          runSpacing: 6,
          children: [
            for (final (kind, name) in items)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  switch (kind) {
                    'phrase' => Container(
                      width: 14,
                      height: 2,
                      color: TBStyle.color(p, kind),
                    ),
                    'grammar' => Container(
                      width: 14,
                      height: 12,
                      decoration: ShapeDecoration(
                        color: TBStyle.grammarFill(p),
                        shape: SquircleBorder(radius: 3, side: BorderSide.none),
                      ),
                    ),
                    _ => Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: TBStyle.color(p, kind),
                        shape: BoxShape.circle,
                      ),
                    ),
                  },
                  const SizedBox(width: 5),
                  Text(name, style: ts(F.cap, c: p.sec)),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _paragraph(
    Palette p,
    TBPage page,
    int pi,
    Set<String> saved,
    LessonMarks found,
    Set<String> grammar,
  ) {
    final para = page.content.paragraphs[pi];
    final style = para.style;
    final size = style == 'title'
        ? _fontSize * 1.55
        : style == 'subtitle'
        ? _fontSize * 1.25
        : _fontSize;
    final weight = style == 'title'
        ? w7
        : style == 'subtitle'
        ? w6
        : null;
    final isBody = style == null;
    final fill = TBStyle.grammarFill(p);
    final spans = <InlineSpan>[];
    for (final (si, sen) in para.sentences.indexed) {
      final marked = grammar.contains('$pi-$si');
      for (final (wi, word) in sen.words.indexed) {
        if (si > 0 || wi > 0) {
          spans.add(
            TextSpan(
              text: ' ',
              style: TextStyle(backgroundColor: marked && wi > 0 ? fill : null),
            ),
          );
        }
        spans.add(
          _span(
            p,
            page,
            (p: pi, s: si, w: wi),
            word,
            saved,
            found,
            marked: marked,
            isBody: isBody,
            fill: fill,
          ),
        );
      }
    }
    return Text.rich(
      // 彎引號、破折號會換到備用字體，行高固定才不會忽寬忽窄
      strutStyle: StrutStyle.fromTextStyle(
        ts(size, w: weight, h: isBody ? 1.33 : 1.26),
        forceStrutHeight: true,
      ),
      TextSpan(
        // iOS：內文多加 0.12 倍字高的行距（標題 0.05），折算成行高約 1.33 / 1.26
        style: ts(size, w: weight, c: p.ink, h: isBody ? 1.33 : 1.26),
        children: spans,
      ),
    );
  }

  TextSpan _span(
    Palette p,
    TBPage page,
    TBPos pos,
    TBWord word,
    Set<String> saved,
    LessonMarks found, {
    required bool marked,
    required bool isBody,
    required Color fill,
  }) {
    final fix = page.correction(pos);
    final text = TBText.apply(fix, word.t);
    final core = page.shown(pos);
    final bold = word.isBold && isBody ? w7 : null;
    if (!core.contains(RegExp(r'\p{L}', unicode: true))) {
      return TextSpan(
        text: text,
        style: TextStyle(
          fontWeight: bold,
          backgroundColor: marked ? fill : null,
        ),
      );
    }
    final entry = Dict.lookup(core);
    final term = entry?.w ?? core.toLowerCase();
    final kind = found.kinds[pos];
    final r = TapGestureRecognizer()..onTap = () => _openWord(page.id, pos);
    _recognizers.add(r);
    final pending = fix?.isPending == true;
    final inPhrase = found.phrase.contains(pos);
    return TextSpan(
      text: text,
      recognizer: r,
      style: TextStyle(
        color: kind != null
            ? TBStyle.color(p, kind)
            : widget.levels
            ? _levelColor(p, entry?.lv)
            : p.ink,
        fontWeight: (kind == 'word' || kind == 'key') && isBody ? w7 : bold,
        backgroundColor: saved.contains(term)
            ? p.accent.withValues(alpha: .16)
            : marked
            ? fill
            : null,
        decoration: pending || inPhrase ? TextDecoration.underline : null,
        decorationStyle: pending
            ? TextDecorationStyle.dashed
            : TextDecorationStyle.solid,
        decorationColor: pending ? p.orange : TBStyle.color(p, 'phrase'),
        decorationThickness: 2,
      ),
    );
  }

  /// 這頁的文法重點：每個標出來的句子和它用到的文法
  Widget _grammarList(
    Palette p,
    TBPage page,
    List<TBMark> marks,
    LessonIndex index,
    bool scanned,
  ) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('本頁文法重點', style: ts(F.headline, w: w6)),
        const SizedBox(height: 10),
        for (final m in marks)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: inkDecoration(p, fill: p.markCard, radius: Radii.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m.g,
                  style: ts(F.sub, w: w6, c: TBStyle.color(p, 'grammar')),
                ),
                const SizedBox(height: 5),
                Text(page.sentence(m.p, m.s), style: ts(F.sub, c: p.ink)),
                if (m.why != null && m.why!.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text('用到：${m.why}', style: ts(F.cap, c: p.sec)),
                ],
                if ((scanned ? LessonScan.points : index.grammar)
                        .where((g) => g.title == m.g)
                        .firstOrNull
                        ?.note
                    case final note?) ...[
                  const SizedBox(height: 5),
                  Text(
                    note,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: ts(F.cap, c: p.sec),
                  ),
                ],
              ],
            ),
          ),
        // iPhone 用 Apple Intelligence 找過的頁面同步過來時，照實說是怎麼找出來的
        Text(
          scanned
              ? '依常見句型找出。拍攝本課單字表後，將以課本所列文法重點為準。'
              : page.content.checkedBy == 'ai'
              ? '由 Apple Intelligence 對照本課單字表的文法重點找出。'
              : '依本課單字表文法重點的句型找出。',
          style: ts(F.cap, c: p.sec),
        ),
      ],
    ),
  );

  /// 點到畫底線的片語就開片語，其他字開單字；兩邊的面板可以互相切過去
  void _openWord(String pageId, TBPos pos) {
    final page = _shelf.page(pageId);
    final phrase = page != null && _shelf.lessonMarks(page).phrase.contains(pos)
        ? _shelf.phraseAt(page, pos)
        : null;
    void word() => unawaited(
      presentSheet(
        context,
        (_) => _WordCard(pageId: pageId, lessonId: widget.lessonId, pos: pos),
        height: 520,
        expandable: true,
      ).then((_) {
        if (mounted) setState(() {});
      }),
    );
    if (phrase == null) return word();
    showPhrase(
      context,
      phrase,
      word: page!.shown(pos),
      onWord: word,
    ).then((_) => mounted ? setState(() {}) : null);
  }
}

/// 「翻譯這段」：裝置上的離線翻譯（iOS 是系統的翻譯面板），課文不會傳出去
class _ParagraphTranslation extends StatefulWidget {
  const _ParagraphTranslation(this.text);
  final String text;
  @override
  State<_ParagraphTranslation> createState() => _ParagraphTranslationState();
}

class _ParagraphTranslationState extends State<_ParagraphTranslation> {
  late Future<String?> _result = _translate();

  // 第一次用要先下載翻譯模型，給久一點
  Future<String?> _translate() =>
      AiTranslate.translate(widget.text)
          .timeout(const Duration(seconds: 90), onTimeout: () => null);

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ListView(
      padding: const EdgeInsets.all(22),
      children: [
        Row(
          children: [
            CircleBtn(
              icon: SFIcons.xmark,
              label: '關閉',
              onTap: () => Navigator.of(context).pop(),
            ),
            const SizedBox(width: 12),
            Text(
              '翻譯',
              style: ts(F.headline, w: w6, c: p.ink),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(widget.text, style: ts(F.body, c: p.ink)),
        const SizedBox(height: 14),
        const Divider(height: 1),
        const SizedBox(height: 14),
        FutureBuilder<String?>(
          future: _result,
          builder: (context, s) {
            if (s.connectionState != ConnectionState.done) {
              return Text('翻譯中…第一次使用需下載翻譯模型。', style: ts(F.sub, c: p.sec));
            }
            if (s.data case final zh?) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(zh, style: ts(F.body, c: p.ink)),
                  const SizedBox(height: 6),
                  Text('Google ML Kit 離線翻譯', style: ts(F.cap, c: p.sec)),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('翻譯未完成，請連接網路後再試一次。', style: ts(F.sub, c: p.sec)),
                const SizedBox(height: 12),
                PillButton(
                  label: '再試一次',
                  onTap: () => setState(() {
                    _result = _translate();
                  }),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// 片語的面板：課本的意思、組成和用法、課文那一句，可以加入我的單字
Future<void> showPhrase(
  BuildContext c,
  LessonPhrase phrase, {
  String? word,
  VoidCallback? onWord,
}) => presentSheet(
  c,
  (_) => _PhrasePage(phrase, word: word, onWord: onWord),
  height: 520,
  expandable: true,
);

class _PhrasePage extends StatelessWidget {
  const _PhrasePage(this.phrase, {this.word, this.onWord});
  final LessonPhrase phrase;

  /// 點到的那個字，可以改看單字
  final String? word;
  final VoidCallback? onWord;

  void _add(BuildContext context) {
    final meanings = phrase.meanings;
    if (meanings.isEmpty) {
      unawaited(showWordConfirm(context, phrase.term));
      return;
    }
    final fresh = AppStore.shared.word(phrase.term) == null;
    final d = Dict.lookup(phrase.term);
    final w = AppStore.shared.add(
      d != null && d.w == phrase.term
          ? d
          : DictEntry.custom(phrase.term, meanings.first),
      meanings: meanings,
    );
    // 課文那一句真的用到這個片語才當例句
    final ex = phrase.sentence;
    if (w != null &&
        ex != null &&
        (fresh || w.example.isEmpty) &&
        WordMatch.found(w.term, ex)) {
      w.example = ex;
      w.exampleZh = '';
      AppStore.shared.save();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppStore.shared,
    builder: (context, _) {
      final p = Palette.of(context);
      final listed = phrase.listed, match = phrase.match;
      final saved = AppStore.shared.word(phrase.term)?.inMyWords ?? false;
      Widget note(String s) => Text(s, style: ts(F.cap, c: p.sec));
      return ListView(
        padding: const EdgeInsets.all(22),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: CircleBtn(
              icon: SFIcons.xmark,
              label: '關閉',
              onTap: () => Navigator.of(context).pop(),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Flexible(
                child: Text(phrase.term, style: ts(30, w: w6)),
              ),
              const SizedBox(width: 8),
              SpeakButton(phrase.term, size: 22),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: DetailTag(listed == null ? '片語' : '這課的片語'),
          ),
          const SizedBox(height: 14),
          if (listed != null && listed.meaning.isNotEmpty) ...[
            Text(
              [?listed.pos, listed.meaning].join(' '),
              style: ts(F.title3, w: w6, c: p.sec),
            ),
            const SizedBox(height: 4),
            note('課本單字表的意思'),
            const SizedBox(height: 14),
          ],
          if (match != null) ...[
            Container(
              decoration: inkDecoration(p, fill: p.card, radius: Radii.lg),
              child: PhraseCard(match.phrase, matched: match.matched),
            ),
            const SizedBox(height: 14),
          ],
          if (phrase.sentence case final s? when s.isNotEmpty) ...[
            Text(s, style: ts(F.body, c: p.ink)),
            const SizedBox(height: 4),
            note('課文中的句子'),
            const SizedBox(height: 14),
          ],
          if (phrase.meanings.isEmpty) ...[
            Text('字典未收錄此片語，加入時將自動翻譯。', style: ts(F.sub, c: p.sec)),
            const SizedBox(height: 14),
          ],
          if (saved)
            Row(
              children: [
                Icon(SFIcons.checkmarkCircleFill, color: p.knowInk, size: 20),
                const SizedBox(width: 6),
                Text(
                  '已在我的單字',
                  style: ts(F.sub, w: w6, c: p.knowInk),
                ),
              ],
            )
          else
            PrimaryButton(label: '加入我的單字', onTap: () => _add(context)),
          if (onWord != null && word != null) ...[
            const SizedBox(height: 14),
            PillButton(
              label: '只看單字「$word」',
              onTap: () {
                Navigator.of(context).pop();
                onWord!();
              },
            ),
          ],
        ],
      );
    },
  );
}

/// 單字表頁整理成清單：生字、一般生字、片語，再來是文法重點
class _VocabPageView extends StatelessWidget {
  const _VocabPageView({
    required this.page,
    required this.fontSize,
    required this.saved,
  });
  final TBPage page;
  final double fontSize;
  final Set<String> saved;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final entries = page.content.entries ?? const <TBEntry>[];
    final grammar = page.content.grammar ?? const <TBGrammar>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('單字表', style: ts(fontSize * 1.55, w: w7)),
        const SizedBox(height: 22),
        for (final kind in const ['word', 'general', 'phrase'])
          if (entries.where((e) => e.kind == kind).toList() case final list
              when list.isNotEmpty) ...[
            Semantics(
              header: true,
              child: Text(
                LessonIndex.kindName(kind),
                style: ts(F.title3, w: w7, c: TBStyle.color(p, kind)),
              ),
            ),
            const SizedBox(height: 6),
            for (final e in list) ...[
              Tap(
                dim: false,
                onTap: () => unawaited(
                  e.kind == 'phrase' || e.t.contains(' ')
                      ? showPhrase(context, LessonPhrase.listed(e))
                      : showWordConfirm(context, e.t),
                ),
                child: _row(p, e),
              ),
              Container(height: .5, color: p.separator),
            ],
            const SizedBox(height: 22),
          ],
        if (grammar.isNotEmpty) ...[
          Semantics(
            header: true,
            child: Text(
              '文法重點',
              style: ts(F.title3, w: w7, c: TBStyle.color(p, 'grammar')),
            ),
          ),
          const SizedBox(height: 10),
          for (final (i, g) in grammar.indexed)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: inkDecoration(p, fill: p.markCard, radius: Radii.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${i + 1}. ${g.title}', style: ts(fontSize, w: w6)),
                  if (g.note != null) ...[
                    const SizedBox(height: 4),
                    Text(g.note!, style: ts(F.sub, c: p.sec)),
                  ],
                ],
              ),
            ),
          Text('課文中使用這些文法的句子會加以標示。', style: ts(F.cap, c: p.sec)),
        ],
        if (entries.isEmpty && grammar.isEmpty)
          Text('本頁未辨識到單字。', style: ts(F.body, c: p.sec)),
      ],
    );
  }

  Widget _row(Palette p, TBEntry e) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              e.t,
              style: ts(fontSize, w: w6, c: p.ink),
            ),
            if (e.pos != null) ...[
              const SizedBox(width: 8),
              Text(
                e.pos!,
                style: ts(
                  F.sub,
                  c: p.sec,
                ).copyWith(fontStyle: FontStyle.italic),
              ),
            ],
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                e.meaning,
                textAlign: TextAlign.end,
                style: ts(F.sub, c: p.sec),
              ),
            ),
            if (saved.contains(Dict.lookup(e.t)?.w ?? e.t)) ...[
              const SizedBox(width: 8),
              Semantics(
                label: '已在我的單字',
                child: Icon(
                  SFIcons.checkmarkCircleFill,
                  size: 17,
                  color: p.knowInk,
                ),
              ),
            ],
          ],
        ),
        // 課本印在單字旁的例句（iOS 的 TBEntry.ex）
        if (e.ex != null && e.ex!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(e.ex!, style: ts(F.sub, c: p.sec)),
          ),
      ],
    ),
  );
}

// MARK: 點字的小卡片

/// 點一個字跳出的小卡片：意思、音標、等級、念出來、加入我的單字，有修正建議的話也在這裡
class _WordCard extends StatefulWidget {
  const _WordCard({
    required this.pageId,
    required this.lessonId,
    required this.pos,
  });
  final String pageId, lessonId;
  final TBPos pos;
  @override
  State<_WordCard> createState() => _WordCardState();
}

class _WordCardState extends State<_WordCard> {
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final page = _shelf.page(widget.pageId);
    if (page == null) return const SizedBox.shrink();
    final shown = page.shown(widget.pos);
    final entry = Dict.lookup(shown);
    final fix = page.correction(widget.pos);
    final listed = _shelf.index(widget.lessonId).entry(shown);
    final saved = AppStore.shared.word(entry?.w ?? shown);
    final lv = int.tryParse(entry?.lv ?? '');
    return ListView(
      padding: const EdgeInsets.all(22),
      children: [
        // iOS：「關閉」在導覽列左上角，單字在下面
        Row(
          children: [
            CircleBtn(
              icon: SFIcons.xmark,
              label: '關閉',
              onTap: () => Navigator.of(context).pop(),
            ),
            const Spacer(),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Flexible(
              child: FitText(entry?.w ?? shown, style: ts(34, w: w6)),
            ),
            const SizedBox(width: 8),
            SpeakButton(entry?.w ?? shown, size: 22),
            const Spacer(),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (entry != null && entry.ipa.isNotEmpty)
              Text('/${entry.ipa}/', style: ts(F.sub, c: p.sec)),
            if (listed != null)
              DetailTag('這課的${LessonIndex.kindName(listed.kind)}'),
            if (lv != null)
              DetailTag('大考 $lv 級')
            else if (entry?.tags.contains('toeic') == true)
              const DetailTag('多益'),
          ],
        ),
        const SizedBox(height: 14),
        if (listed != null && listed.meaning.isNotEmpty) ...[
          Text(
            [?listed.pos, listed.meaning].join(' '),
            style: ts(F.title3, w: w6, c: p.sec),
          ),
          const SizedBox(height: 4),
          Text('課本單字表的意思', style: ts(F.cap, c: p.sec)),
          const SizedBox(height: 14),
        ] else if (entry != null && entry.zh.isNotEmpty) ...[
          Text(
            [
              entry.pos,
              entry.zh.take(3).join('；'),
            ].where((s) => s.isNotEmpty).join(' '),
            style: ts(F.title3, w: w6, c: p.sec),
          ),
          const SizedBox(height: 14),
        ] else ...[
          Text('字典未收錄此單字，加入時將自動翻譯。', style: ts(F.sub, c: p.sec)),
          const SizedBox(height: 14),
        ],
        // 這個字在句子裡是片語的一部分：點進去看整個片語
        if (_shelf.phraseAt(page, widget.pos) case final phrase?)
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            decoration: inkDecoration(p, fill: p.card, radius: Radii.md),
            child: RowTile(
              title: phrase.term,
              subtitle: ['片語', ...phrase.meanings.take(2)].join('・'),
              chevron: true,
              onTap: () => unawaited(showPhrase(context, phrase)),
            ),
          ),
        if (fix != null && fix.isPending) _suggestion(p, page, fix),
        if (fix != null && fix.status == 'accepted')
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(
              '原辨識為「${fix.original}」，已修改為「${fix.suggestion}」（${fix.sourceName}）',
              style: ts(F.foot, c: p.sec),
            ),
          ),
        if (saved?.inMyWords == true)
          Row(
            children: [
              Icon(SFIcons.checkmarkCircleFill, color: p.knowInk, size: 20),
              const SizedBox(width: 6),
              Text(
                '已在我的單字',
                style: ts(F.sub, w: w6, c: p.knowInk),
              ),
            ],
          )
        else
          PrimaryButton(
            label: '加入我的單字',
            onTap: () => _add(entry, shown, listed),
          ),
        const SizedBox(height: 14),
        PillButton(
          label: '修改辨識結果',
          icon: SFIcons.squarePencil,
          onTap: () => promptText(
            context,
            '修改辨識結果',
            hint: '正確的字',
            message: '僅修改此單字，課文其他內容不受影響。',
            initial: shown,
            confirm: '儲存',
            valid: (t) => t.trim().isNotEmpty,
            onDone: (t) {
              final w = page.content.word(widget.pos);
              if (w == null) return;
              _shelf.setCorrection(
                page.id,
                TBCorrection(
                  p: widget.pos.p,
                  s: widget.pos.s,
                  w: widget.pos.w,
                  original: w.core,
                  suggestion: t.trim(),
                  source: 'manual',
                  status: 'accepted',
                ),
              );
              if (mounted) setState(() {});
            },
          ),
        ),
      ],
    );
  }

  /// 課本單字表有這個字的話，用單字表上的意思加入
  void _add(DictEntry? entry, String shown, TBEntry? listed) {
    final meanings = listed?.zh == null || listed!.zh!.isEmpty
        ? null
        : listed.zh;
    if (entry != null && entry.zh.isNotEmpty) {
      AppStore.shared.add(entry, meanings: meanings);
    } else if (listed != null && meanings != null) {
      AppStore.shared.add(
        DictEntry.custom(listed.t, meanings.first),
        meanings: meanings,
      );
    } else {
      unawaited(
        showWordConfirm(
          context,
          shown.toLowerCase(),
          onAdded: (_) => mounted ? setState(() {}) : null,
        ),
      );
      return;
    }
    setState(() {});
  }

  Widget _suggestion(Palette p, TBPage page, TBCorrection fix) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(14),
    decoration: inkDecoration(
      p,
      fill: Color.alphaBlend(p.orange.withValues(alpha: .12), p.card),
      radius: Radii.md,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '原本：${fix.original} → 建議：${fix.suggestion}',
          style: ts(F.headline, w: w6),
        ),
        const SizedBox(height: 4),
        Text('由${fix.sourceName}找出，可能為辨識錯誤', style: ts(F.cap, c: p.sec)),
        const SizedBox(height: 8),
        Text(
          page.sentence(widget.pos.p, widget.pos.s),
          style: ts(F.sub, c: p.sec),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: PrimaryButton(
                label: '接受',
                height: 42,
                onTap: () {
                  _shelf.setCorrection(page.id, fix..status = 'accepted');
                  setState(() {});
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: PillButton(
                label: '保留原文',
                height: 42,
                onTap: () {
                  _shelf.setCorrection(page.id, fix..status = 'rejected');
                  setState(() {});
                },
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

// MARK: 這課的生字

class _LessonWords extends StatefulWidget {
  const _LessonWords({required this.lessonId});
  final String lessonId;
  @override
  State<_LessonWords> createState() => _LessonWordsState();
}

class _LessonWordsState extends State<_LessonWords> {
  /// 課文粗體字裡勾選要一起加入的字（照 iOS 的 picked）
  final _picked = <String>{};

  /// 字典沒有的粗體字，由 AI 或離線翻譯補上的意思（照 iOS 的 filled）
  final _filled = <String, String>{};
  bool _filling = false;

  LessonWord _withFilled(LessonWord w) {
    final zh = _filled[w.entry.w];
    if (zh == null || w.entry.zh.isNotEmpty) return w;
    final e = w.entry;
    return LessonWord(
      DictEntry(
        w: e.w,
        ipa: e.ipa,
        pos: e.pos,
        zh: [zh],
        def: e.def,
        ex: e.ex,
        exZh: e.exZh,
        lv: e.lv,
      ),
      w.kind,
      [zh],
      example: w.example,
      unsure: w.unsure,
    );
  }

  Future<void> _fill(List<String> terms) async {
    setState(() => _filling = true);
    for (final t in terms) {
      final r = await WordTranslator.meaning(t);
      if (!mounted) return;
      if (r != null) setState(() => _filled[t] = r.text);
    }
    setState(() => _filling = false);
    if (terms.every((t) => !_filled.containsKey(t))) {
      unawaited(showAlert(context, '查不到意思，請連接網路後再試一次'));
    }
  }

  Widget _wordRow(Palette p, LessonWord w) => RowTile(
    titleWidget: Row(
      children: [
        RowWord(w.entry.w, style: ts(F.headline, w: w6)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            w.meanings?.firstOrNull ?? w.entry.zh.firstOrNull ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ts(F.sub, c: p.sec),
          ),
        ),
      ],
    ),
    value: int.tryParse(w.entry.lv) != null
        ? '${w.entry.lv} 級'
        : const ['雅思', '托福'].contains(w.entry.lv)
        ? w.entry.lv
        : w.entry.tags.contains('toeic')
        ? '多益'
        : null,
    onTap: () => _open(w),
  );

  void _open(LessonWord w) => unawaited(
    w.kind == 'phrase' || w.entry.w.contains(' ')
        ? showPhrase(context, w.phrase)
        : showWordConfirm(context, w.entry.w),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppStore.shared,
    builder: (context, _) {
      final p = Palette.of(context);
      final saved = AppStore.shared.words
          .where((w) => w.inMyWords)
          .map((w) => w.term)
          .toSet();
      final all = _shelf.lessonWords(widget.lessonId);
      final fresh = all.where((w) => !saved.contains(w.entry.w)).toList();
      final fromList = _shelf.index(widget.lessonId).entries.isNotEmpty;
      // 粗體字要一個一個確認，「全部加入」不包含它們（照 iOS）
      final pending = fresh
          .where((w) => w.kind == 'bold')
          .map(_withFilled)
          .toList();
      final blank = [
        for (final w in pending)
          if (w.entry.zh.isEmpty) w.entry.w,
      ];
      final addable = pending
          .where((w) => w.entry.zh.isNotEmpty && !w.unsure)
          .toList();
      final chosen = addable.where((w) => _picked.contains(w.entry.w)).toList();
      final ready = fresh
          .where(
            (w) =>
                w.kind != 'bold' && !(LessonScan.markWords && w.kind == 'dict'),
          )
          .toList();
      final easy = fresh
          .where((w) => LessonScan.markWords && w.kind == 'dict')
          .toList();
      void addAll(List<LessonWord> words, bool study) =>
          addWithinQuota(context, [for (final w in words) w.entry], () {
            final added = [
              for (final w in words)
                ?AppStore.shared.add(w.entry, meanings: w.meanings),
            ];
            if (study && added.isNotEmpty) {
              unawaited(
                startStudy(
                  context,
                  _shelf.lesson(widget.lessonId)?.title ?? '本課生字',
                  added,
                ),
              );
            }
          });
      return CustomScrollView(
        slivers: [
          const SliverToBoxAdapter(child: SizedBox(height: 8)),
          if (fresh.isEmpty)
            Sec(
              headerWidget: Text('本課生字', style: ts(F.headline, w: w6)),
              children: [
                NoteRow(
                  all.isEmpty
                      ? '本課尚無大考或多益單字。拍攝課本單字表後，將以課本所列生字為準。'
                      : '本課生字均已收錄於「我的單字」。',
                  font: F.sub,
                ),
              ],
            ),
          for (final kind in [
            'word',
            'general',
            'key',
            'phrase',
            if (!LessonScan.markWords) 'dict',
          ])
            if (fresh.where((w) => w.kind == kind).toList() case final list
                when list.isNotEmpty)
              Sec(
                headerWidget: Text(
                  kind == 'dict' ? '本課生字' : LessonIndex.kindName(kind),
                  style: ts(F.headline, w: w6),
                ),
                footer: kind == 'key'
                    ? '大考 4 級以上與雅思、托福單字。拍攝本課單字表後，將以課本所列生字為準。'
                    : kind == 'dict'
                    ? '本課尚未收藏的大考字和多益字。'
                    : null,
                children: [for (final w in list) _wordRow(p, w)],
              ),
          if (pending.isNotEmpty)
            Sec(
              headerWidget: Text('課文粗體字・待確認', style: ts(F.headline, w: w6)),
              footer: '依印刷粗細判斷，可能有誤。意思取自內建字典或標示的 AI 補充，請對照課本後再加入。',
              children: [
                for (final w in pending)
                  RowTile(
                    titleWidget: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Text(w.entry.w, style: ts(F.headline, w: w6)),
                            if (w.entry.pos.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Text(
                                w.entry.pos,
                                style: ts(
                                  F.cap,
                                  c: p.sec,
                                ).copyWith(fontStyle: FontStyle.italic),
                              ),
                            ],
                            for (final (on, tag) in [
                              (_filled.containsKey(w.entry.w), 'AI 補充'),
                              (w.unsure, '辨識待確認'),
                            ])
                              if (on) ...[
                                const SizedBox(width: 6),
                                Text(
                                  tag,
                                  style: ts(F.cap, w: w6, c: p.unsureInk),
                                ),
                              ],
                          ],
                        ),
                        Text(
                          w.entry.zh.isEmpty
                              ? '中文待確認'
                              : w.entry.zh.take(3).join('；'),
                          style: ts(F.sub, c: p.sec),
                        ),
                        if (w.example case final ex?)
                          Text(
                            ex,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: ts(F.cap, c: p.sec),
                          ),
                      ],
                    ),
                    // 沒有意思的字不能勾選，要點進去用小卡片確認（照 iOS）
                    trailing: w.entry.zh.isEmpty
                        ? null
                        : Tap(
                            label: '選取 ${w.entry.w}',
                            onTap: () => setState(() {
                              if (!_picked.remove(w.entry.w)) {
                                _picked.add(w.entry.w);
                              }
                            }),
                            child: Icon(
                              _picked.contains(w.entry.w)
                                  ? SFIcons.checkmarkCircleFill
                                  : SFIcons.circle,
                              size: 22,
                              color: p.accent,
                            ),
                          ),
                    onTap: () => _open(w),
                  ),
                if (addable.isNotEmpty) ...[
                  RowTile(
                    leading: Icon(SFIcons.checklist, size: 22, color: p.accent),
                    title: chosen.length == addable.length ? '取消全選' : '全選',
                    titleColor: p.accent,
                    onTap: () => setState(() {
                      final allChosen = chosen.length == addable.length;
                      _picked
                        ..clear()
                        ..addAll(
                          allChosen
                              ? const <String>[]
                              : addable.map((w) => w.entry.w),
                        );
                    }),
                  ),
                  RowTile(
                    leading: Icon(
                      SFIcons.plusCircle,
                      size: 22,
                      color: p.accent,
                    ),
                    title: '加入所選 ${chosen.length} 個',
                    titleColor: p.accent,
                    onTap: chosen.isEmpty
                        ? null
                        : () {
                            addAll(chosen, false);
                            setState(_picked.clear);
                          },
                  ),
                ],
                if (blank.isNotEmpty && AppSettings.shared.aiTranslate)
                  RowTile(
                    leading: Icon(SFIcons.sparkles, size: 22, color: p.accent),
                    title: _filling ? '查詢中…' : '以 AI 補充 ${blank.length} 個單字的意思',
                    titleColor: p.accent,
                    onTap: _filling ? null : () => unawaited(_fill(blank)),
                  ),
              ],
            ),
          if (ready.isNotEmpty)
            Sec(
              footer: fromList ? '將以課本單字表的意思加入。' : null,
              children: [
                RowTile(
                  leading: Icon(SFIcons.plusCircle, size: 22, color: p.accent),
                  title: '全部加入 ${ready.length} 個',
                  titleColor: p.accent,
                  onTap: () => addAll(ready, false),
                ),
                RowTile(
                  leading: Icon(SFIcons.playCircle, size: 22, color: p.accent),
                  title: '加入並開始練習',
                  titleColor: p.accent,
                  onTap: () => addAll(ready, true),
                ),
              ],
            ),
          if (all.isNotEmpty)
            Sec(
              footer: '將本課單字分享給使用相同課本的同學，不含課文與照片。',
              children: [
                RowTile(
                  leading: Icon(
                    SFIcons.squareArrowUp,
                    size: 21,
                    color: p.accent,
                  ),
                  title: '投稿本課單字',
                  titleColor: p.accent,
                  onTap: () => submitLesson(context, widget.lessonId),
                ),
              ],
            ),
          if (easy.isNotEmpty)
            Sec(
              headerWidget: Text('其他單字', style: ts(F.headline, w: w6)),
              footer: '較基礎的大考字與多益字，可點選後個別加入。',
              children: [for (final w in easy) _wordRow(p, w)],
            ),
        ],
      );
    },
  );
}

/// 課本專區的列：沒有 Pro 時的小鎖頭
Widget? proLock(Palette p, ProFeature f) => ProStore.shared.has(f)
    ? null
    : Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(SFIcons.lockFill, size: 14, color: p.sec),
          const SizedBox(width: 3),
          Text(
            'Pro',
            style: ts(F.cap, w: w6, c: p.sec),
          ),
        ],
      );
