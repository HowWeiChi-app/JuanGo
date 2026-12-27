// 課本單字：學生投稿自己課本的單字，審核通過後大家都能搜尋和加入（supabase/49_課本投稿.sql）。
// 只送出單字、詞性、中文，不含課文和照片。和 iPhone 版 BookWords.swift 相同。

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud.dart';
import 'dev_demo.dart';
import 'groups.dart';
import 'pro.dart';
import 'scan_check.dart';
import 'sf_icons.dart';
import 'sheets.dart';
import 'textbook.dart';
import 'textbook_structure.dart';
import 'theme.dart';
import 'widgets.dart';
import 'word_scan_page.dart' show ScanIssueActions;
import 'word_report.dart';

/// 投稿時可以選的課本，伺服器上可以隨時增加（juango_book_catalog）
class BookCatalog {
  BookCatalog(Map<String, dynamic> j)
    : id = j['id'] as int,
      publisher = j['publisher'] as String,
      book = j['book'] as String,
      lessons = j['lessons'] as int? ?? 9;
  final int id, lessons;
  final String publisher, book;
}

class BookSubmission {
  BookSubmission(Map<String, dynamic> j)
    : id = j['id'] as int,
      publisher = j['publisher'] as String? ?? '',
      book = j['book'] as String,
      lesson = j['lesson'] as String,
      count = j['word_count'] as int? ?? 0,
      status = j['status'] as String? ?? 'approved',
      note = j['note'] as String? ?? '',
      catalogId = j['catalog_id'] as int?,
      replaces = j['replaces'] as int?;
  final int id, count;
  final int? catalogId;

  /// 這份是哪一課的修訂：通過後取代那一課
  final int? replaces;
  final String publisher, book, lesson, status, note;

  /// 加入字庫時的清單名稱
  String get listName => '$book $lesson';

  String get statusText => switch (status) {
    'pending' => replaces == null ? '審核中' : '修訂審核中',
    'rejected' => replaces == null ? '未通過' : '修訂未通過',
    _ => '已公開',
  };
}

/// 同一本課本已公開的課次，順序照伺服器給的（出版社、書名、第幾課）
class BookGroup {
  BookGroup(this.publisher, this.book);
  final String publisher, book;
  final lessons = <BookSubmission>[];

  static List<BookGroup> of(List<BookSubmission> all) {
    final groups = <String, BookGroup>{};
    for (final b in all) {
      groups
          .putIfAbsent(
            '${b.publisher}\n${b.book}',
            () => BookGroup(b.publisher, b.book),
          )
          .lessons
          .add(b);
    }
    return groups.values.toList();
  }
}

class BookWords {
  static const minWords = 5, maxWords = 300;

  /// 免費版能存幾課（和課文書架一樣試用 1 課）。搜尋、瀏覽、投稿不限；自己投稿的不計算
  static const freeLessons = 1;
  static const _savedKey = 'bookWordsSaved';

  static Future<bool> canSave(int id) async {
    if (ProStore.shared.has(ProFeature.bookWords)) return true;
    final saved =
        (await SharedPreferences.getInstance()).getStringList(_savedKey) ??
        const [];
    return saved.contains('$id') || saved.length < freeLessons;
  }

  /// 投稿時當場加入的單字放在這個清單，例如「課本單字 12-22」
  static String get quickList {
    final d = DateTime.now();
    return '課本單字 ${d.month}-${d.day}';
  }

  static Future<void> markSaved(int id) async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList(
      _savedKey,
      {...?p.getStringList(_savedKey), '$id'}.toList(),
    );
  }

  static Future<Object?> _rpc(String name, Map<String, dynamic> args) async =>
      devDemo(name) ??
      // 沒登入也能搜尋和回報
      await Cloud.shared.rpc(
        name,
        args,
        const Duration(seconds: 15),
        Cloud.shared.signedIn,
      );

  static List<BookSubmission> _list(Object? j) => [
    for (final x in j as List? ?? const [])
      BookSubmission(x as Map<String, dynamic>),
  ];

  static Future<List<BookSubmission>> search(String q) async =>
      _list(await _rpc('book_search', {'p_query': q}));
  static Future<List<BookSubmission>> mine() async =>
      _list(await _rpc('book_submissions_mine', const {}));
  static Future<void> remove(int id) =>
      _rpc('book_submission_remove', {'p_id': id});
  static Future<List<SharedWord>> words(int id) async => [
    for (final x in await _rpc('book_words', {'p_id': id}) as List? ?? const [])
      SharedWord.fromJson(x as Map<String, dynamic>),
  ];
  static Future<List<BookCatalog>> catalog() async => [
    for (final x in await _rpc('book_catalog', const {}) as List? ?? const [])
      BookCatalog(x as Map<String, dynamic>),
  ];

  /// [id] 是改了再送的那一份，新的投稿沒有；[catalog] 沒有時用打的書名
  static Future<void> save({
    int? id,
    int? catalog,
    String publisher = '',
    String book = '',
    required String lesson,
    required List<SharedWord> words,
  }) => _rpc('book_save', {
    'p_id': id,
    'p_catalog': catalog,
    'p_publisher': publisher,
    'p_book': book,
    'p_lesson': lesson,
    'p_words': words,
  });

  static const wordKinds = [
    ('spelling', '拼字錯誤'),
    ('pos', '詞性錯誤'),
    ('meaning', '中文意思錯誤'),
    ('other', '其他'),
  ];
  static const lessonKinds = [
    ('book', '書名或課次錯誤'),
    ('missing', '缺少單字'),
    ('other', '其他'),
  ];

  /// 回報已公開的一課；[word] 沒有就是整課
  static Future<void> report(
    int id,
    String? word,
    String kind,
    String note,
  ) async => _rpc('book_report', {
    'p_client_id': WordReport.uuid(),
    'p_id': id,
    'p_word': word,
    'p_kind': kind,
    'p_note': note.trim(),
    'p_app_version': appVersion,
    'p_platform': 'android',
    'p_device': await WordReport.device(),
  });

  /// 投稿可以選的詞性
  static const posOptions = [
    '',
    'n.',
    'v.',
    'n./v.',
    'adj.',
    'adv.',
    'prep.',
    'conj.',
    'pron.',
    'phr.',
  ];
  static final _term = RegExp(r"^[a-z][a-z .'/()-]*$");
  static bool validTerm(String w) => w.length <= 60 && _term.hasMatch(w);

  static final _lesson = RegExp(
    r'^\s*(?:lesson|unit|l|u|第)?\s*\.?\s*(\d{1,2})\s*課?\s*$',
    caseSensitive: false,
  );

  /// 「L9」「Lesson 9」「第 9 課」是第幾課；有標題或看不出來就沒有
  static int? lessonNo(String s) =>
      int.tryParse(_lesson.firstMatch(s)?.group(1) ?? '');

  /// 這一課可以投稿的字：要有中文；課本單字表列的先勾選，字典配的由使用者自己勾
  static List<({SharedWord word, bool listed})> ofLesson(String lessonId) => [
    for (final w in Shelf.shared.lessonWords(lessonId))
      if ((w.meanings ?? w.entry.zh).isNotEmpty)
        (
          word: SharedWord(w.entry.w, w.entry.pos, w.meanings ?? w.entry.zh),
          listed: w.meanings != null,
        ),
  ];
}

/// 投稿需要登入
bool _needLogin(BuildContext c) {
  if (Cloud.shared.signedIn) return false;
  unawaited(showAlert(c, '投稿課本單字', message: '請先至「設定 › 帳號」登入。'));
  return true;
}

/// 從「本課生字」投稿
void submitLesson(BuildContext c, String lessonId) {
  if (_needLogin(c)) return;
  final lesson = Shelf.shared.lesson(lessonId);
  final words = BookWords.ofLesson(lessonId);
  if (words.length < BookWords.minWords) {
    unawaited(
      showAlert(
        c,
        '單字不足',
        message: '至少需要 ${BookWords.minWords} 個附中文意思的單字，請先拍攝本課的單字表。',
      ),
    );
    return;
  }
  unawaited(
    presentFull(
      c,
      BookSubmitPage(
        book: Shelf.shared.book(lesson?.bookId ?? '')?.title ?? '',
        lesson: lesson?.title ?? '',
        words: [for (final x in words) x.word],
        picked: {
          for (final x in words)
            if (x.listed) x.word.w,
        },
      ),
    ),
  );
}

// MARK: 搜尋和我的投稿

class BookWordsPage extends StatefulWidget {
  const BookWordsPage({super.key});
  @override
  State<BookWordsPage> createState() => _BookWordsPageState();
}

class _BookWordsPageState extends State<BookWordsPage> {
  final _query = TextEditingController();
  Timer? _typing;
  List<BookSubmission>? _found, _mine;
  String? _failed;

  @override
  void initState() {
    super.initState();
    unawaited(_search());
    unawaited(_loadMine());
  }

  @override
  void dispose() {
    _typing?.cancel();
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final q = _query.text.trim();
    try {
      final r = await BookWords.search(q);
      if (mounted && q == _query.text.trim()) {
        setState(() {
          _found = r;
          _failed = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _failed = serverMessage(e));
    }
  }

  /// 打開一課；改了再送之後兩份清單都重新載入
  Future<void> _open(BookSubmission b) async {
    final mine = _mine ?? const [];
    await pushPage(
      context,
      BookSubmissionPage(
        book: b,
        mine: mine.any((m) => m.id == b.id),
        revision: mine.where((m) => m.replaces == b.id).firstOrNull,
      ),
    );
    await Future.wait([_loadMine(), _search()]);
  }

  Future<void> _loadMine() async {
    if (!Cloud.shared.signedIn) return;
    try {
      final r = await BookWords.mine();
      if (mounted) setState(() => _mine = r);
    } catch (_) {}
  }

  void _submit() {
    if (_needLogin(context)) return;
    unawaited(
      pickOwnWords(context, '選擇要投稿的單字', quickList: BookWords.quickList, (
        _,
        words,
      ) async {
        final ok = [
          for (final w in words)
            if (w.zh.isNotEmpty) w,
        ];
        await presentFull(
          context,
          BookSubmitPage(
            words: ok,
            picked: {for (final w in ok.take(BookWords.maxWords)) w.w},
          ),
        );
        await _loadMine();
      }),
    );
  }

  static List<(String, List<BookGroup>)> _publishers(List<BookSubmission> all) {
    final m = <String, List<BookGroup>>{};
    for (final g in BookGroup.of(all)) {
      (m[g.publisher.isEmpty ? '其他' : g.publisher] ??= []).add(g);
    }
    return [for (final e in m.entries) (e.key, e.value)];
  }

  Widget _row(Palette p, BookSubmission b, {bool mine = false}) {
    final row = RowTile(
      leading: Icon(SFIcons.book, size: 22, color: p.accent),
      title: '${b.book}・${b.lesson}',
      subtitle: [
        if (b.publisher.isNotEmpty) b.publisher,
        '${b.count} 個字',
        if (mine) b.statusText,
        if (mine && b.note.isNotEmpty) b.note,
      ].join('・'),
      subtitleLines: mine ? 3 : 1,
      chevron: true,
      onTap: () => unawaited(_open(b)),
    );
    if (!mine || b.status == 'approved') return row;
    return SwipeRow(
      actions: [
        SwipeAction(
          '收回',
          SFIcons.trash,
          p.destructive,
          () => confirmAction(
            context,
            '收回「${b.book}・${b.lesson}」？',
            message: b.replaces == null ? '收回後可以重新投稿。' : '已公開的內容不受影響。',
            label: '收回',
            onConfirm: () async {
              try {
                await BookWords.remove(b.id);
              } catch (e) {
                if (mounted) {
                  await showAlert(context, '無法收回', message: serverMessage(e));
                }
              }
              await _loadMine();
            },
          ),
        ),
      ],
      child: row,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final found = _found;
    final mine = _mine ?? const [];
    return NavPage(
      title: '課本單字 (Beta)',
      large: true,
      search: SearchBox(
        controller: _query,
        hint: '搜尋書名、出版社或課次',
        onChanged: (_) {
          setState(() {});
          _typing?.cancel();
          _typing = Timer(const Duration(milliseconds: 350), _search);
        },
      ),
      slivers: [
        Sec(
          footer: '只會送出單字、詞性和中文意思，不含課文與照片。審核通過後公開給所有使用者。',
          children: [
            RowTile(
              leading: Icon(SFIcons.plusCircleFill, size: 23, color: p.accent),
              title: '投稿課本單字',
              titleStyle: ts(F.headline, w: w6, c: p.accent),
              onTap: _submit,
            ),
          ],
        ),
        if (mine.isNotEmpty)
          Sec(
            header: '我的投稿',
            footer: mine.any((b) => b.status != 'approved')
                ? '向左滑可收回尚未公開的投稿。'
                : null,
            children: [for (final b in mine) _row(p, b, mine: true)],
          ),
        // 沒有搜尋時照出版社、書名分組；搜尋時直接列出符合的課次
        if (_failed == null &&
            found != null &&
            found.isNotEmpty &&
            _query.text.trim().isEmpty)
          for (final (i, g) in _publishers(found).indexed)
            Sec(
              header: i == 0 ? '已公開的課本・${g.$1}' : g.$1,
              children: [
                for (final b in g.$2)
                  RowTile(
                    leading: Icon(SFIcons.book, size: 22, color: p.accent),
                    title: b.book,
                    subtitle: '${b.lessons.length} 課',
                    chevron: true,
                    onTap: () =>
                        unawaited(pushPage(context, _BookPage(b, _open))),
                  ),
              ],
            )
        else
          Sec(
            header: '已公開的課本',
            children: [
              if (_failed != null || (found != null && found.isEmpty))
                NoteRow(
                  _failed ??
                      (_query.text.trim().isEmpty
                          ? '目前沒有公開的課本單字。'
                          : '找不到符合的課本單字。'),
                )
              else if (found == null)
                const Padding(
                  padding: EdgeInsets.all(18),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                for (final b in found) _row(p, b),
            ],
          ),
      ],
    );
  }
}

/// 一本課本已公開的課次
class _BookPage extends StatelessWidget {
  const _BookPage(this.group, this.open);
  final BookGroup group;
  final Future<void> Function(BookSubmission) open;

  @override
  Widget build(BuildContext context) => NavPage(
    title: group.book,
    large: true,
    slivers: [
      Sec(
        header: group.publisher.isEmpty ? null : group.publisher,
        children: [
          for (final b in group.lessons)
            RowTile(
              title: b.lesson,
              value: '${b.count} 個字',
              chevron: true,
              onTap: () => unawaited(open(b)),
            ),
        ],
      ),
    ],
  );
}

// MARK: 一課的單字

class BookSubmissionPage extends StatefulWidget {
  const BookSubmissionPage({
    super.key,
    required this.book,
    this.mine = false,
    this.revision,
  });
  final BookSubmission book;

  /// 已公開的這一課有還沒通過的修訂：編輯時從修訂接著改
  final BookSubmission? revision;

  /// 自己投稿的：不算免費版的課數
  final bool mine;
  @override
  State<BookSubmissionPage> createState() => _BookSubmissionPageState();
}

class _BookSubmissionPageState extends State<BookSubmissionPage> {
  List<SharedWord>? _words;
  String? _failed;
  bool _canSave = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    unawaited(_check());
    ProStore.shared.addListener(_check);
  }

  @override
  void dispose() {
    ProStore.shared.removeListener(_check);
    super.dispose();
  }

  Future<void> _check() async {
    final ok = widget.mine || await BookWords.canSave(widget.book.id);
    if (mounted && ok != _canSave) setState(() => _canSave = ok);
  }

  void _save(List<SharedWord> words) {
    if (!_canSave) {
      unawaited(presentFull(context, const ProPaywall()));
      return;
    }
    unawaited(
      confirmImport(context, SharedWord.file(widget.book.listName, words), (m) {
        if (!widget.mine) unawaited(BookWords.markSaved(widget.book.id));
        unawaited(showAlert(context, m));
      }),
    );
  }

  bool _opening = false;

  Future<void> _edit() async {
    final b = widget.revision ?? widget.book;
    setState(() => _opening = true);
    try {
      final words = await BookWords.words(b.id);
      if (!mounted) return;
      final sent = await presentFull<bool>(
        context,
        BookSubmitPage(
          editing: b,
          book: b.book,
          lesson: b.lesson,
          words: words,
          picked: {for (final w in words) w.w},
        ),
      );
      if (sent == true && mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        await showAlert(context, '無法載入', message: serverMessage(e));
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  void _report([SharedWord? w]) => unawaited(
    presentSheet(context, (_) => _BookReportPage(widget.book, w?.w)),
  );

  Future<void> _load() async {
    try {
      final w = await BookWords.words(widget.book.id);
      if (mounted) setState(() => _words = w);
    } catch (e) {
      if (mounted) setState(() => _failed = serverMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final b = widget.book;
    final words = _words;
    return NavPage(
      title: b.lesson,
      large: true,
      slivers: [
        if (widget.mine)
          Sec(
            header: '我的投稿',
            footer: switch (b.status) {
              'approved' => '重新審核通過前，其他使用者看到的仍是目前的內容。',
              _ when b.replaces != null => '通過後將取代已公開的內容。',
              _ => null,
            },
            children: [
              RowTile(
                title: (widget.revision ?? b).statusText,
                subtitle: (widget.revision ?? b).note.isEmpty
                    ? null
                    : (widget.revision ?? b).note,
                subtitleLines: 4,
              ),
              RowTile(
                leading: Icon(SFIcons.pencil, size: 22, color: p.accent),
                title: _opening ? '載入中…' : '編輯並重新送審',
                titleColor: p.accent,
                onTap: _opening ? null : () => unawaited(_edit()),
              ),
            ],
          ),
        if (words != null && words.isNotEmpty)
          Sec(
            footer: _canSave
                ? '由使用者投稿，內容僅供參考。將加入「我的單字」與同名清單。'
                : '免費版可存 ${BookWords.freeLessons} 課，升級 Pro 即不限課數。',
            children: [
              RowTile(
                leading: Icon(
                  _canSave ? SFIcons.plusCircle : SFIcons.lockFill,
                  size: 22,
                  color: p.accent,
                ),
                title: '存到我的字庫（${words.length} 個）',
                titleColor: p.accent,
                onTap: () => _save(words),
              ),
            ],
          ),
        if (words == null)
          Sec(
            children: [
              Padding(
                padding: const EdgeInsets.all(18),
                child: _failed == null
                    ? const Center(child: CircularProgressIndicator())
                    : Text(_failed!, style: ts(F.body, c: p.sec)),
              ),
            ],
          )
        else
          Sec(
            header: [b.book, b.publisher].where((x) => x.isNotEmpty).join('・'),
            count: words.length,
            builder: (_, i) => SharedWordRow(
              words[i],
              trailing: widget.mine
                  ? null
                  : Tap(
                      label: '回報「${words[i].w}」',
                      onTap: () => _report(words[i]),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Icon(
                          SFIcons.exclamationmarkBubble,
                          size: 19,
                          color: p.sec,
                        ),
                      ),
                    ),
              onTap: () => showWordConfirm(context, words[i].w),
            ),
          ),
        if (words != null && !widget.mine)
          Sec(
            footer: '單字有誤，請點選該單字右側的回報圖示。',
            children: [
              RowTile(
                leading: Icon(
                  SFIcons.exclamationmarkBubble,
                  size: 21,
                  color: p.accent,
                ),
                title: '回報這一課',
                titleColor: p.accent,
                onTap: _report,
              ),
            ],
          ),
      ],
    );
  }
}

// MARK: 回報

class _BookReportPage extends StatefulWidget {
  const _BookReportPage(this.book, this.word);
  final BookSubmission book;

  /// 沒有就是回報整課
  final String? word;
  @override
  State<_BookReportPage> createState() => _BookReportPageState();
}

class _BookReportPageState extends State<_BookReportPage> {
  final _note = TextEditingController();
  String? _kind;
  bool _sending = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  /// 缺字、其他要寫清楚才知道怎麼改
  bool get _needsNote => _kind == 'missing' || _kind == 'other';

  Future<void> _send() async {
    setState(() => _sending = true);
    try {
      await BookWords.report(widget.book.id, widget.word, _kind!, _note.text);
      if (!mounted) return;
      await showAlert(context, '已送出，感謝您的回報');
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      await showAlert(context, '無法送出', message: serverMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final b = widget.book;
    return NavPage(
      title: '回報問題',
      leading: BarIcon(
        icon: SFIcons.xmark,
        label: '取消',
        onTap: () => Navigator.of(context).pop(),
      ),
      actions: [
        if (_kind != null &&
            !_sending &&
            !(_needsNote && _note.text.trim().isEmpty))
          BarIcon(
            icon: SFIcons.checkmark,
            label: '送出',
            color: p.accent,
            onTap: () => unawaited(_send()),
          ),
      ],
      slivers: [
        Sec(
          header: '「${widget.word ?? '${b.book} ${b.lesson}'}」的問題類型',
          children: [
            for (final (id, label)
                in widget.word == null
                    ? BookWords.lessonKinds
                    : BookWords.wordKinds)
              RowTile(
                title: label,
                trailing: _kind == id
                    ? Icon(SFIcons.checkmark, color: p.accent)
                    : null,
                onTap: () => setState(() => _kind = id),
              ),
          ],
        ),
        Sec(
          footer:
              '將附上課本名稱與 App 版本。${_note.text.length} / ${WordReport.noteLimit}',
          children: [
            _Field(
              _note,
              _needsNote ? '請說明問題' : '補充說明，選填',
              WordReport.noteLimit,
              lines: 5,
              onChanged: () => setState(() {}),
            ),
          ],
        ),
      ],
    );
  }
}

/// 卡片裡的一格輸入
class _Field extends StatelessWidget {
  const _Field(
    this.controller,
    this.hint,
    this.max, {
    this.lines = 1,
    required this.onChanged,
  });
  final TextEditingController controller;
  final String hint;
  final int max, lines;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: TextField(
        controller: controller,
        onChanged: (_) => onChanged(),
        maxLength: max,
        minLines: lines > 1 ? 2 : 1,
        maxLines: lines,
        style: ts(F.body, c: p.ink),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: ts(F.body, c: p.hint),
          border: InputBorder.none,
          counterText: '',
        ),
      ),
    );
  }
}

// MARK: 投稿

class BookSubmitPage extends StatefulWidget {
  const BookSubmitPage({
    super.key,
    this.editing,
    this.book = '',
    this.lesson = '',
    required this.words,
    required this.picked,
  });

  /// 改了再送的那一份；新的投稿沒有
  final BookSubmission? editing;
  final String book, lesson;
  final List<SharedWord> words;
  final Set<String> picked;
  @override
  State<BookSubmitPage> createState() => _BookSubmitPageState();
}

class _BookSubmitPageState extends State<BookSubmitPage> {
  static const _lastKey = 'bookWordsCatalog';
  late final _publisher = TextEditingController(
    text: widget.editing?.publisher ?? '',
  );
  late final _book = TextEditingController(text: widget.book);
  late final _lesson = TextEditingController(text: widget.lesson);

  /// 這次要送出的字（「•••」改回「…」）；只改這裡，不動使用者自己的單字
  late final _words = [
    for (final w in widget.words)
      SharedWord(w.w, w.pos, w.zh.map(GlossaryParser.ellipsis).toList()),
  ];
  late final _picked = {...widget.picked};

  /// 可疑的字（ScanCheck），等使用者確認；確認過就拿掉
  late final _issues = {for (final w in _words) w.w: ?_issue(w)};
  bool _sending = false;

  /// 課本列表；還在載入時是 null，載入失敗是空的（改用打字）
  List<BookCatalog>? _catalog;
  String? _from;
  BookCatalog? _chosen;

  /// 列表上沒有這本課本，自己填
  bool _manual = false;

  /// 選了第幾課；[_otherLesson] 是不照課次編號的（例如複習單元）
  int? _no;
  bool _otherLesson = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadCatalog());
  }

  @override
  void dispose() {
    _publisher.dispose();
    _book.dispose();
    _lesson.dispose();
    super.dispose();
  }

  Future<void> _loadCatalog() async {
    List<BookCatalog> list;
    try {
      list = await BookWords.catalog();
    } catch (_) {
      list = const [];
    }
    final last = (await SharedPreferences.getInstance()).getInt(_lastKey);
    if (!mounted) return;
    setState(() {
      _catalog = list;
      final e = widget.editing;
      // 新的投稿先帶上次選的課本；從課文書架來的書名不一定是同一本，讓使用者自己選
      final id =
          e?.catalogId ?? (e == null && widget.book.isEmpty ? last : null);
      _chosen = list.where((c) => c.id == id).firstOrNull;
      _from = _chosen?.publisher;
      _manual = list.isEmpty || (e != null && _chosen == null);
      final text = widget.lesson.trim(), n = BookWords.lessonNo(text);
      if (n != null && n > 0 && n <= (_chosen?.lessons ?? 99)) {
        _no = n;
      } else {
        _otherLesson = text.isNotEmpty;
      }
    });
  }

  String get _lessonText => _manual || _otherLesson
      ? _lesson.text.trim()
      : _no == null
      ? ''
      : 'L$_no';

  bool get _ready =>
      !_sending &&
      _catalog != null &&
      (_manual ? _book.text.trim().isNotEmpty : _chosen != null) &&
      _lessonText.isNotEmpty &&
      _picked.length >= BookWords.minWords &&
      _picked.length <= BookWords.maxWords;

  Future<void> _send() async {
    setState(() => _sending = true);
    try {
      final chosen = _manual ? null : _chosen;
      await BookWords.save(
        id: widget.editing?.id,
        catalog: chosen?.id,
        publisher: chosen?.publisher ?? _publisher.text.trim(),
        book: chosen?.book ?? _book.text.trim(),
        lesson: _lessonText,
        words: [
          for (final w in _words)
            if (_picked.contains(w.w)) w,
        ],
      );
      if (chosen != null) {
        await (await SharedPreferences.getInstance()).setInt(
          _lastKey,
          chosen.id,
        );
      }
      if (!mounted) return;
      final e = widget.editing;
      await showAlert(
        context,
        e == null ? '已送出投稿' : '已重新送審',
        message: e != null && (e.status == 'approved' || e.replaces != null)
            ? '審核通過後將取代已公開的內容。'
            : '審核通過後將公開。可於「新增 › 課本單字」查看進度。',
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _sending = false);
        await showAlert(context, '無法送出', message: serverMessage(e));
      }
    }
  }

  static ScanIssue? _issue(SharedWord w) =>
      ScanCheck.issue(GlossaryEntry(w.w, w.pos, w.zh));

  void _accept(SharedWord w) => setState(() {
    final issue = _issues.remove(w.w), i = _words.indexOf(w);
    if (issue == null || i < 0) return;
    final to = issue.suggestion;
    if (issue.kind == ScanIssueKind.pos) {
      _words[i] = SharedWord(w.w, to, w.zh);
      return;
    }
    if (_picked.remove(w.w)) _picked.add(to);
    // 投稿裡本來就有這個字：留原本那筆
    if (_words.any((x) => x.w == to)) {
      _words.removeAt(i);
      return;
    }
    _words[i] = SharedWord(to, w.pos, w.zh);
    if (_issue(_words[i]) case final next?) _issues[to] = next;
  });

  void _trySend() {
    final unsure = [
      for (final w in _words)
        if (_issues.containsKey(w.w) && _picked.contains(w.w)) w.w,
    ];
    if (unsure.isEmpty) return unawaited(_send());
    unawaited(
      showAlert(
        context,
        '${unsure.length} 個單字尚未確認',
        message: ScanCheck.summary(unsure),
        actions: [
          AlertAction('仍要送出', onTap: () => unawaited(_send())),
          const AlertAction('返回檢查', bold: true),
        ],
      ),
    );
  }

  /// 修改一個單字；[old] 沒有就是新增
  Future<void> _editWord([SharedWord? old]) async {
    final w = await presentSheet<SharedWord>(
      context,
      (_) => _WordEditPage(old, {
        for (final x in _words)
          if (x.w != old?.w) x.w.toLowerCase(),
      }),
    );
    if (w == null || !mounted) return;
    setState(() {
      final on = old == null || _picked.remove(old.w);
      final i = old == null ? -1 : _words.indexOf(old);
      if (i < 0) {
        _words.insert(0, w);
      } else {
        _words[i] = w;
      }
      if (on) _picked.add(w.w);
      // 只改中文：確認過的不再問一次
      if (old != null && old.w == w.w && old.pos == w.pos) return;
      _issues.remove(old?.w);
      if (_issue(w) case final next?) _issues[w.w] = next;
    });
  }

  /// 一列選單：左邊項目，右邊目前的值
  Widget _choose(String title, String? value, List<MenuEntry> Function() e) =>
      MenuBtn(
        label: title,
        entries: e,
        child: RowTile(title: title, value: value ?? '請選擇'),
      );

  List<Widget> _place(Palette p) {
    final list = _catalog;
    if (list == null) {
      return const [
        Padding(
          padding: EdgeInsets.all(18),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    void changed() => setState(() {});
    Widget link(String title, IconData icon, bool manual) => RowTile(
      leading: Icon(icon, size: 21, color: p.accent),
      title: title,
      titleColor: p.accent,
      onTap: () => setState(() {
        _manual = manual;
        if (manual && _lesson.text.trim().isEmpty && _no != null) {
          _lesson.text = 'L$_no';
        }
      }),
    );
    if (_manual) {
      return [
        _Field(_publisher, '出版社', 20, onChanged: changed),
        _Field(_book, '書名，例如「高中英文 3」', 40, onChanged: changed),
        _Field(_lesson, '課次，例如「L2」', 40, onChanged: changed),
        if (list.isNotEmpty) link('從列表選擇課本', SFIcons.checklist, false),
      ];
    }
    return [
      _choose(
        '出版社',
        _from,
        () => [
          for (final x in {for (final c in list) c.publisher})
            MenuEntry(
              x,
              checked: _from == x,
              onTap: () => setState(() {
                if (_from != x) _chosen = null;
                _from = x;
              }),
            ),
        ],
      ),
      if (_from != null)
        _choose(
          '書名',
          _chosen?.book,
          () => [
            for (final c in list)
              if (c.publisher == _from)
                MenuEntry(
                  c.book,
                  checked: _chosen?.id == c.id,
                  onTap: () => setState(() {
                    _chosen = c;
                    if ((_no ?? 0) > c.lessons) _no = null;
                  }),
                ),
          ],
        ),
      if (_chosen case final c?) ...[
        _choose(
          '課次',
          _otherLesson
              ? '其他'
              : _no == null
              ? null
              : 'L$_no',
          () => [
            for (var n = 1; n <= c.lessons; n++)
              MenuEntry(
                'L$n',
                checked: !_otherLesson && _no == n,
                onTap: () => setState(() {
                  _no = n;
                  _otherLesson = false;
                }),
              ),
            MenuEntry(
              '其他',
              checked: _otherLesson,
              onTap: () => setState(() => _otherLesson = true),
            ),
          ],
        ),
        if (_otherLesson)
          _Field(_lesson, '單元名稱，例如「Review 1」', 40, onChanged: changed),
      ],
      link('找不到我的課本', SFIcons.pencil, true),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final all = _picked.length == _words.length;
    final title = widget.editing == null ? '投稿課本單字' : '編輯投稿';
    final unsure = [
      for (final w in _words)
        if (_issues.containsKey(w.w)) w,
    ];
    final sure = [
      for (final w in _words)
        if (!_issues.containsKey(w.w)) w,
    ];
    Widget row(SharedWord w) {
      final on = _picked.contains(w.w);
      return SharedWordRow(
        w,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Tap(
              label: '編輯「${w.w}」',
              onTap: () => unawaited(_editWord(w)),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Icon(SFIcons.pencil, size: 20, color: p.sec),
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              on ? SFIcons.checkmarkCircleFill : SFIcons.circle,
              size: 22,
              color: on ? p.accent : p.sec,
            ),
          ],
        ),
        onTap: () => setState(() {
          if (!_picked.remove(w.w)) _picked.add(w.w);
        }),
      );
    }

    return NavPage(
      title: title,
      large: true,
      close: true,
      actions: [
        if (_ready)
          BarIcon(
            icon: SFIcons.checkmark,
            label: '送出',
            color: p.accent,
            onTap: _trySend,
          ),
      ],
      slivers: [
        if (widget.editing case final e? when e.note.isNotEmpty)
          Sec(header: '未通過原因', children: [NoteRow(e.note)]),
        Sec(
          header: '課本',
          footer: !_manual || _catalog == null
              ? null
              : _catalog!.isEmpty
              ? '目前無法載入課本列表，請直接填寫。'
              : '不在列表上的課本將由人工審核，所需時間較長。',
          children: _place(p),
        ),
        Sec(
          footer: '只會送出單字、詞性和中文意思，不含課文與照片。請先確認內容正確，審核通過後公開給所有使用者。',
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: PrimaryButton(
                label: _sending ? '送出中…' : '送出 ${_picked.length} 個單字',
                width: double.infinity,
                onTap: _ready ? _trySend : null,
              ),
            ),
          ],
        ),
        if (unsure.isNotEmpty)
          Sec(
            header: '請確認（${unsure.length}）',
            footer: '拼字或詞性可能有誤，請對照課本。課本確實這樣寫，請選「保留」。',
            children: [
              for (final w in unsure)
                Column(
                  key: ValueKey(w.w),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    row(w),
                    ScanIssueActions(
                      _issues[w.w]!,
                      onAccept: () => _accept(w),
                      onKeep: () => setState(() => _issues.remove(w.w)),
                    ),
                  ],
                ),
            ],
          ),
        Sec(
          header: '單字（${BookWords.minWords}–${BookWords.maxWords} 個）',
          count: sure.length + 2,
          builder: (_, i) {
            if (i == 0) {
              return RowTile(
                leading: Icon(SFIcons.checklist, size: 22, color: p.accent),
                title: all ? '取消全選' : '全選',
                titleColor: p.accent,
                onTap: () => setState(() {
                  _picked.clear();
                  if (!all) _picked.addAll(_words.map((w) => w.w));
                }),
              );
            }
            if (i == 1) {
              return RowTile(
                leading: Icon(SFIcons.plusCircle, size: 22, color: p.accent),
                title: '新增單字',
                titleColor: p.accent,
                onTap: () => unawaited(_editWord()),
              );
            }
            return row(sure[i - 2]);
          },
        ),
      ],
    );
  }
}

/// 改投稿裡的一個單字。只改這次投稿，不動自己字庫裡的
class _WordEditPage extends StatefulWidget {
  const _WordEditPage(this.word, this.taken);
  final SharedWord? word;

  /// 這次投稿已經有的其他單字
  final Set<String> taken;
  @override
  State<_WordEditPage> createState() => _WordEditPageState();
}

class _WordEditPageState extends State<_WordEditPage> {
  late final _w = TextEditingController(text: widget.word?.w ?? '');
  late final _zh = TextEditingController(text: widget.word?.zh.join('；') ?? '');
  late String _pos = widget.word?.pos ?? 'n.';

  @override
  void dispose() {
    _w.dispose();
    _zh.dispose();
    super.dispose();
  }

  String get _term => _w.text.trim().toLowerCase().replaceAll('’', "'");
  List<String> get _meanings => [
    for (final m in _zh.text.split(RegExp('[；;\n]')))
      if (m.trim().isNotEmpty) m.trim(),
  ];
  String? get _problem => _term.isEmpty
      ? null
      : widget.taken.contains(_term)
      ? '此單字已在這次投稿中。'
      : !BookWords.validTerm(_term)
      ? '單字只能使用英文字母。'
      : null;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    void changed() => setState(() {});
    return NavPage(
      title: widget.word == null ? '新增單字' : '編輯單字',
      leading: BarIcon(
        icon: SFIcons.xmark,
        label: '取消',
        onTap: () => Navigator.of(context).pop(),
      ),
      actions: [
        if (_term.isNotEmpty && _problem == null && _meanings.isNotEmpty)
          BarIcon(
            icon: SFIcons.checkmark,
            label: '完成',
            color: p.accent,
            onTap: () =>
                Navigator.of(context).pop(SharedWord(_term, _pos, _meanings)),
          ),
      ],
      slivers: [
        Sec(
          header: '單字',
          footer: _problem,
          children: [
            _Field(_w, '英文單字或片語', 60, onChanged: changed),
            MenuBtn(
              label: '詞性',
              entries: () => [
                for (final x in {...BookWords.posOptions, _pos})
                  MenuEntry(
                    x.isEmpty ? '未標示' : x,
                    checked: _pos == x,
                    onTap: () => setState(() => _pos = x),
                  ),
              ],
              child: RowTile(title: '詞性', value: _pos.isEmpty ? '未標示' : _pos),
            ),
          ],
        ),
        Sec(
          header: '中文意思',
          footer: '多個意思請以「；」分隔。',
          children: [
            _Field(_zh, '例如「港口；避風港」', 200, lines: 4, onChanged: changed),
          ],
        ),
      ],
    );
  }
}
