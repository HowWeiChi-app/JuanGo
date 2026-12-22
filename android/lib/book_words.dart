// 課本單字：學生投稿自己課本的單字，審核通過後大家都能搜尋和加入（supabase/49_課本投稿.sql）。
// 只送出單字、詞性、中文，不含課文和照片。和 iPhone 版 BookWords.swift 相同。

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud.dart';
import 'dev_demo.dart';
import 'groups.dart';
import 'pro.dart';
import 'sf_icons.dart';
import 'sheets.dart';
import 'textbook.dart';
import 'textbook_structure.dart';
import 'theme.dart';
import 'widgets.dart';

class BookSubmission {
  BookSubmission(Map<String, dynamic> j)
    : id = j['id'] as int,
      publisher = j['publisher'] as String? ?? '',
      book = j['book'] as String,
      lesson = j['lesson'] as String,
      count = j['word_count'] as int? ?? 0,
      status = j['status'] as String? ?? 'approved',
      note = j['note'] as String? ?? '';
  final int id, count;
  final String publisher, book, lesson, status, note;

  /// 加入字庫時的清單名稱
  String get listName => '$book $lesson';

  String get statusText => switch (status) {
    'pending' => '審核中',
    'rejected' => '未通過',
    _ => '已公開',
  };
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
      await Cloud.shared.rpc(name, args, const Duration(seconds: 15));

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
  static Future<void> submit(
    String publisher,
    String book,
    String lesson,
    List<SharedWord> words,
  ) => _rpc('book_submit', {
    'p_publisher': publisher,
    'p_book': book,
    'p_lesson': lesson,
    'p_words': words,
  });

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
      chevron: true,
      onTap: () => pushPage(context, BookSubmissionPage(book: b, mine: mine)),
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
            message: '收回後可以重新投稿。',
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

// MARK: 一課的單字

class BookSubmissionPage extends StatefulWidget {
  const BookSubmissionPage({super.key, required this.book, this.mine = false});
  final BookSubmission book;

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
              onTap: () => showWordConfirm(context, words[i].w),
            ),
          ),
      ],
    );
  }
}

// MARK: 投稿

class BookSubmitPage extends StatefulWidget {
  const BookSubmitPage({
    super.key,
    this.book = '',
    this.lesson = '',
    required this.words,
    required this.picked,
  });
  final String book, lesson;
  final List<SharedWord> words;
  final Set<String> picked;
  @override
  State<BookSubmitPage> createState() => _BookSubmitPageState();
}

class _BookSubmitPageState extends State<BookSubmitPage> {
  final _publisher = TextEditingController();
  late final _book = TextEditingController(text: widget.book);
  late final _lesson = TextEditingController(text: widget.lesson);
  late final _picked = {...widget.picked};
  bool _sending = false;

  @override
  void dispose() {
    _publisher.dispose();
    _book.dispose();
    _lesson.dispose();
    super.dispose();
  }

  bool get _ready =>
      !_sending &&
      _book.text.trim().isNotEmpty &&
      _lesson.text.trim().isNotEmpty &&
      _picked.length >= BookWords.minWords &&
      _picked.length <= BookWords.maxWords;

  Future<void> _send() async {
    setState(() => _sending = true);
    try {
      await BookWords.submit(
        _publisher.text.trim(),
        _book.text.trim(),
        _lesson.text.trim(),
        [
          for (final w in widget.words)
            if (_picked.contains(w.w)) w,
        ],
      );
      if (!mounted) return;
      await showAlert(context, '已送出投稿', message: '審核通過後將公開。可於「新增 › 課本單字」查看進度。');
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() => _sending = false);
        await showAlert(context, '無法送出', message: serverMessage(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    Widget field(TextEditingController c, String hint, int max) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: TextField(
        controller: c,
        onChanged: (_) => setState(() {}),
        maxLength: max,
        style: ts(F.body, c: p.ink),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: ts(F.body, c: p.hint),
          border: InputBorder.none,
          counterText: '',
        ),
      ),
    );
    final all = _picked.length == widget.words.length;
    return NavPage(
      title: '投稿課本單字',
      large: true,
      close: true,
      actions: [
        if (_ready)
          BarIcon(
            icon: SFIcons.checkmark,
            label: '送出',
            color: p.accent,
            onTap: () => unawaited(_send()),
          ),
      ],
      slivers: [
        Sec(
          header: '課本',
          children: [
            field(_book, '書名，例如「高中英文 第三冊」', 40),
            field(_lesson, '課次，例如「第 2 課」', 40),
            field(_publisher, '出版社，選填', 20),
          ],
        ),
        Sec(
          footer: '只會送出單字、詞性和中文意思，不含課文與照片。請先確認內容正確，審核通過後公開給所有使用者。',
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: PrimaryButton(
                label: _sending ? '送出中…' : '送出 ${_picked.length} 個單字',
                width: double.infinity,
                onTap: _ready ? () => unawaited(_send()) : null,
              ),
            ),
          ],
        ),
        Sec(
          header: '單字（${BookWords.minWords}–${BookWords.maxWords} 個）',
          count: widget.words.length + 1,
          builder: (_, i) {
            if (i == 0) {
              return RowTile(
                leading: Icon(SFIcons.checklist, size: 22, color: p.accent),
                title: all ? '取消全選' : '全選',
                titleColor: p.accent,
                onTap: () => setState(() {
                  _picked.clear();
                  if (!all) _picked.addAll(widget.words.map((w) => w.w));
                }),
              );
            }
            final w = widget.words[i - 1];
            final on = _picked.contains(w.w);
            return SharedWordRow(
              w,
              trailing: Icon(
                on ? SFIcons.checkmarkCircleFill : SFIcons.circle,
                size: 22,
                color: on ? p.accent : p.sec,
              ),
              onTap: () => setState(() {
                if (!_picked.remove(w.w)) _picked.add(w.w);
              }),
            );
          },
        ),
      ],
    );
  }
}
