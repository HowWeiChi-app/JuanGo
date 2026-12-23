// 使用者的資料：單字、清單、學習紀錄。整份存成 App 資料夾裡的一個 JSON 檔。
// 備份檔的格式和 iOS 版相同，兩邊可以互相匯入。

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'clock.dart';
import 'content_patch.dart';
import 'dictionary.dart';
import 'mistake_analysis.dart';
import 'models.dart';
import 'settings.dart';
import 'word_quota.dart';

class AppStore extends ChangeNotifier {
  AppStore._();
  static AppStore shared = AppStore._();

  /// 測試用：換一份乾淨的資料，不碰檔案
  @visibleForTesting
  static void resetForTest() => shared = AppStore._();

  final _byTerm = <String, Word>{};
  final lists = <WordList>[];

  /// 依時間由舊到新
  final logs = <ReviewLog>[];

  /// 刪掉的字和刪除時間；放進備份，同步時別台裝置跟著刪，雲端也不會再帶回來
  final removed = <String, DateTime>{};

  /// 喜歡、清單和學習進度的取消紀錄（用 [SyncChange.key] 找），用法和 [removed] 一樣
  final changes = <String, SyncChange>{};

  /// 上面兩份紀錄是哪個帳號的
  String? recordsOwner;

  /// 舊版的刪字倒數，打開 App 時清掉
  var countdown = Countdown();

  /// 這支手機看過 Pro，或伺服器說這個帳號的 Pro 到期過（只有這樣超過上限才有寬限期）
  bool hadPro = false;

  /// Pro 到期後開始超過 1000 個單字的時間（30 天寬限期從這裡算），再訂閱 Pro 才清掉
  DateTime? overSince;

  /// 寬限期的三次提醒已經看過第幾次
  int quotaWarned = 0;

  /// 套用過的「例句全部覆蓋」號碼（修正檔的 reset）
  int contentReset = 0;

  /// 上一次的 AI 錯因分析，和「同意傳送常錯的單字」；只留在這支手機
  MistakeReport? mistakeReport;
  bool mistakeConsent = false;

  /// 清除紀錄或登出時加一：還在路上的分析回來後就不存
  int mistakeRound = 0;

  File? _file;
  Timer? _timer;
  Stats? _stats;
  int _nextListId = 1;

  Iterable<Word> get words => _byTerm.values;
  List<Word> get wordList => _byTerm.values.toList(growable: false);
  Word? word(String term) => _byTerm[term.toLowerCase()];
  Stats get stats => _stats ??= Stats(logs, wordList);
  Iterable<Word> get studyable => words.where((w) => w.studyable);
  List<Word> wordsIn(WordList l) =>
      words.where((w) => w.lists.contains(l.id)).toList();

  Future<void> load() async {
    final dir = await getApplicationSupportDirectory();
    final file = _file = File('${dir.path}/library.json');
    if (!file.existsSync()) return;
    try {
      final j = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      for (final m in (j['words'] as List? ?? const [])) {
        final w = Word.fromJson(m as Map<String, dynamic>);
        _byTerm[w.term] = w;
      }
      for (final m in (j['lists'] as List? ?? const [])) {
        lists.add(WordList.fromJson(m as Map<String, dynamic>));
      }
      for (final m in (j['logs'] as List? ?? const [])) {
        logs.add(ReviewLog.fromJson(m as Map<String, dynamic>));
      }
      logs.sort((a, b) => a.date.compareTo(b.date));
      _mergeRecords(j);
      recordsOwner = j['recordsOwner'] as String?;
      if (j['countdown'] is Map)
        countdown = Countdown.fromJson(
          (j['countdown'] as Map).cast<String, dynamic>(),
        );
      final over = j['overSince'] as int?;
      overSince = over == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(over);
      quotaWarned = j['quotaWarned'] as int? ?? 0;
      hadPro = j['hadPro'] as bool? ?? false;
      contentReset = j['contentReset'] as int? ?? 0;
      mistakeReport = MistakeReport.fromJson(j['mistakeReport']);
      mistakeConsent = j['mistakeConsent'] as bool? ?? false;
      _nextListId = lists.fold(0, (n, l) => l.id > n ? l.id : n) + 1;
    } catch (e) {
      // 檔案壞掉時留一份副本，不直接蓋掉使用者的資料
      debugPrint('library.json 讀取失敗：$e');
      await file.copy('${file.path}.broken');
    }
  }

  /// 已存的單字：還是舊內建內容（沒換過、沒改過）的才跟著修正檔換。
  /// [reset] 只管例句，意思和解釋不受影響
  void applyContentPatch(List<Map<String, dynamic>> patch, {int reset = 0}) {
    final overwrite = reset > contentReset;
    var changed = false;
    for (final p in patch) {
      final set = p['set'] as Map<String, dynamic>;
      final was = p['was'] as Map<String, dynamic>?;
      final old = was?['ex'] as List?;
      final w = word(p['w'] as String);
      if (w == null) continue;
      if (SavedWordFix.apply(w, p)) changed = true;
      // 按「換一句」換成第二句的字，跟著第二句的修正走
      final old2 = was?['ex2'] as List?;
      if (!overwrite &&
          set['ex2'] != null &&
          w.example.isNotEmpty &&
          w.example != set['ex2'] &&
          (old2?.contains(w.example) ?? false)) {
        w.example = set['ex2'] as String;
        w.exampleZh = set['ex2Zh'] as String? ?? '';
        changed = true;
        continue;
      }
      if (old == null || set['ex'] == null) continue;
      if (w.example == set['ex']) continue;
      if (!overwrite && (w.example.isEmpty || !old.contains(w.example)))
        continue;
      w.example = set['ex'] as String;
      w.exampleZh = set['exZh'] as String? ?? '';
      changed = true;
    }
    if (overwrite) contentReset = reset;
    if (changed || overwrite) save();
  }

  /// 資料改變：畫面立刻更新，存檔等 0.4 秒合併（連續答題不用每次都寫檔）
  void save() {
    _stats = null;
    notifyListeners();
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 400), flush);
  }

  /// App 進背景時也會呼叫。先寫暫存檔再改名，寫到一半被關掉也不會壞
  Future<void> flush() async {
    _timer?.cancel();
    final file = _file;
    if (file == null) return;
    final data = jsonEncode({
      'words': words.map((w) => w.toJson()).toList(),
      'lists': lists.map((l) => l.toJson()).toList(),
      'logs': logs.map((l) => l.toJson(local: true)).toList(),
      'removed': _removedJson(),
      'changes': _changesJson(),
      if (recordsOwner != null) 'recordsOwner': recordsOwner,
      'countdown': countdown.toJson(),
      if (overSince != null) 'overSince': overSince!.millisecondsSinceEpoch,
      if (quotaWarned > 0) 'quotaWarned': quotaWarned,
      if (hadPro) 'hadPro': true,
      if (contentReset > 0) 'contentReset': contentReset,
      if (mistakeReport != null) 'mistakeReport': mistakeReport!.toJson(),
      if (mistakeConsent) 'mistakeConsent': true,
    });
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(data, flush: true);
    await tmp.rename(file.path);
  }

  /// 存一個字。被免費版 1000 字上限擋下時回傳 null（並跳出提示）；fromExam 的字不算，一律存
  Word? add(
    DictEntry e, {
    List<String>? meanings,
    WordList? list,
    bool myWords = true,
    bool fromExam = false,
  }) {
    var w = word(e.w);
    if (!fromExam &&
        WordQuota.takesPlace(e, w, myWords: myWords, toList: list != null) &&
        !WordQuota.hasRoom) {
      WordQuota.stopped();
      return null;
    }
    if (w != null) {
      if (meanings != null && meanings.isNotEmpty)
        w.meanings = List.of(meanings);
      if (myWords) file(w, null);
      if (list != null) file(w, list);
    } else {
      w = Word.fromEntry(e, meanings: meanings)
        ..inMyWords = myWords
        ..fromExam = fromExam;
      if (list != null) w.lists.add(list.id);
      _byTerm[w.term.toLowerCase()] = w;
    }
    save();
    return w;
  }

  void remove(Word w) => removeAll([w]);

  void removeAll(Iterable<Word> ws) {
    for (final w in ws.toList()) {
      if (_byTerm.remove(w.term.toLowerCase()) != null) _markRemoved(w);
    }
    save();
  }

  /// 加進清單，list 是 null 就是「我的單字」。呼叫的人要 save()
  void file(Word w, WordList? list) {
    if (list != null) {
      if (w.lists.add(list.id))
        _mark('in', true, term: w.term, list: list.name);
    } else if (!w.inMyWords) {
      w.inMyWords = true;
      _mark('my', true, term: w.term);
    }
  }

  /// 從清單拿掉，list 是 null 就是「我的單字」。呼叫的人要 save()
  void unfile(Word w, WordList? list) {
    if (list != null) {
      if (w.lists.remove(list.id))
        _mark('in', false, term: w.term, list: list.name, after: w.addedAt);
    } else if (w.inMyWords) {
      w.inMyWords = false;
      _mark('my', false, term: w.term, after: w.addedAt);
    }
  }

  void setFavorite(Word w, bool value) {
    if (w.favorite == value) return;
    w.favorite = value;
    _mark('fav', value, term: w.term, after: w.addedAt);
    save();
  }

  /// 從「我的單字」拿掉；還在清單或喜歡裡的字要留著
  void removeFromMyWords(Word w) {
    if (w.lists.isEmpty && !w.favorite) {
      remove(w);
    } else {
      unfile(w, null);
      save();
    }
  }

  void toggleFavorite(Word w) {
    // 放進喜歡也佔名額
    if (!WordQuota.admit(w)) return;
    setFavorite(w, !w.favorite);
  }

  bool isNewListName(String name) {
    final n = name.trim();
    return n.isNotEmpty &&
        !WordList.builtInNames.contains(n) &&
        lists.every((l) => l.name != n);
  }

  WordList createList(String name, {DateTime? createdAt, String folder = ''}) {
    final l = WordList(
      id: _nextListId++,
      name: name.trim(),
      createdAt: createdAt,
    );
    lists.add(l);
    if (folder.isNotEmpty) _fileInFolder(l, folder);
    save();
    return l;
  }

  void deleteList(WordList l) {
    _markFolder(l.folder, true); // 刪掉最後一個清單，資料夾還在
    if (lists.remove(l)) _mark('list', false, list: l.name, after: l.createdAt);
    for (final w in words) {
      w.lists.remove(l.id);
    }
    save();
  }

  /// 同步用名字對清單，改名記成舊的沒了、新的出現（同 iOS）
  void renameList(WordList l, String name) {
    if (!isNewListName(name)) return;
    _mark('list', false, list: l.name, after: l.createdAt);
    l.name = name.trim();
    _mark('list', true, list: l.name, after: l.createdAt);
    save();
  }

  // MARK: 資料夾

  // 像檔案管理器一樣可以一層一層放：清單的 folder 存完整路徑「高一/英文」（舊版會把整串當成一個名稱，資料不會壞）。
  // 裡面沒有清單的資料夾記在同步紀錄裡（kind 'folder'），所以空資料夾也留得住、也會同步。和 iOS 的 Folders.swift 相同。

  Set<String> get _keptFolders => {
    for (final c in changes.values)
      if (c.kind == 'folder' && c.on) c.list,
  };

  void _markFolder(String path, bool on) {
    if (path.isEmpty) return;
    final had = changes[SyncChange.keyFor('folder', list: path)]?.on ?? false;
    if (had != on) _mark('folder', on, list: path);
  }

  /// 全部資料夾（含每一層的上層），照樹狀順序
  List<String> get folderNames {
    final out = <String>{};
    for (final p in {..._keptFolders, for (final l in lists) l.folder}) {
      var path = p.split('/').where((s) => s.isNotEmpty).join('/');
      while (path.isNotEmpty && out.add(path)) {
        path = FolderPath.parent(path);
      }
    }
    return out.toList()..sort(FolderPath.compare);
  }

  /// 這一層裡的資料夾；空字串是最外層
  List<String> foldersIn(String path) =>
      folderNames.where((f) => FolderPath.parent(f) == path).toList();

  List<WordList> listsInFolder(String folder) =>
      lists.where((l) => l.folder == folder).toList();

  /// 資料夾裡直接看得到幾樣東西
  int folderCount(String path) =>
      foldersIn(path).length + listsInFolder(path).length;

  void _fileInFolder(WordList l, String folder) {
    if (l.folder == folder) return;
    _markFolder(l.folder, true); // 最後一個清單搬走後，原本的資料夾還在
    _markFolder(folder, true);
    l.folder = folder;
    l.folderAt = _now();
  }

  void createFolder(String path) {
    _markFolder(path, true);
    save();
  }

  /// folder 是空字串就是不放入資料夾
  void moveToFolder(WordList l, String folder) {
    _fileInFolder(l, folder);
    save();
  }

  /// 可以把資料夾搬到這裡：不能放進自己裡面，那一層也不能有同名的
  bool canMoveFolder(String folder, String parent) =>
      !FolderPath.contains(folder, parent) &&
      !folderNames.contains(FolderPath.join(parent, FolderPath.name(folder)));

  void _repath(String old, String Function(String) to) {
    for (final l in lists) {
      if (FolderPath.contains(old, l.folder)) {
        l.folder = to(l.folder);
        l.folderAt = _now();
      }
    }
    for (final f in _keptFolders.where((f) => FolderPath.contains(old, f))) {
      _markFolder(f, false);
      _markFolder(to(f), true);
    }
  }

  /// 改名或搬到別的地方：裡面的清單和資料夾一起跟著走
  void moveFolder(String old, String path) {
    if (old == path || path.isEmpty || FolderPath.contains(old, path)) return;
    _markFolder(FolderPath.parent(old), true);
    _repath(old, (f) => path + f.substring(old.length));
    _markFolder(path, true);
    save();
  }

  /// 解散資料夾：裡面的東西移到上一層，清單和單字都留著
  void dissolveFolder(String path) {
    final up = FolderPath.parent(path);
    _repath(
      path,
      (f) => f == path ? up : FolderPath.join(up, f.substring(path.length + 1)),
    );
    _markFolder(up, true);
    save();
  }

  /// 資料夾 [path] 直接放的清單換成 [picked]，拿出來的回到上一層；[old] 是改名前的路徑，新資料夾是 null
  void saveFolder(String? old, String path, Set<int> picked) {
    if (old != null) moveFolder(old, path);
    _markFolder(path, true);
    for (final l in lists) {
      if (picked.contains(l.id)) {
        _fileInFolder(l, path);
      } else if (l.folder == path) {
        _fileInFolder(l, FolderPath.parent(path));
      }
    }
    save();
  }

  void addLog(ReviewLog l) => logs.add(l);
  void removeLog(ReviewLog l) => logs.remove(l);

  static void _resetWord(Word w) {
    w.srsLevel = 0;
    w.dueDate = null;
    w.lastReviewed = null;
    w.reviewCount = 0;
  }

  void resetProgress() {
    words.forEach(_resetWord);
    logs.clear();
    mistakeReport = null;
    mistakeRound += 1;
    _mark('progress', false);
    save();
  }

  /// 清除所有單字與紀錄：同步後雲端和別台裝置也一起清掉
  void wipe() {
    words.forEach(_markRemoved);
    for (final l in lists) {
      _mark('list', false, list: l.name, after: l.createdAt);
    }
    for (final f in _keptFolders) {
      _markFolder(f, false);
    }
    _mark('progress', false);
    _byTerm.clear();
    lists.clear();
    logs.clear();
    mistakeReport = null;
    mistakeRound += 1;
    mistakeConsent = false;
    save();
  }

  /// 登出：帳號的單字、清單、紀錄和考前倒數都從這支手機移除（雲端還有一份）
  void wipeAccount() {
    _byTerm.clear();
    lists.clear();
    logs.clear();
    mistakeReport = null;
    mistakeRound += 1;
    mistakeConsent = false;
    removed.clear();
    changes.clear();
    recordsOwner = null;
    countdown = Countdown();
    overSince = null;
    quotaWarned = 0;
    hadPro = false;
    save();
  }

  // MARK: 備份與分享清單

  /// 內建字典裡拼法完全相同的字，備份會省略和它一樣的內容
  static DictEntry? _dictionary(String term) {
    final e = Dict.lookup(term);
    return e != null && e.w == term ? e : null;
  }

  /// 備份（有進度）省略字典已有的內容和預設值，大小能少掉大半；分享的清單照舊全部寫出，舊版也讀得懂
  static Map<String, dynamic> _record(Word w, {required bool progress}) {
    final d = progress ? _dictionary(w.term) : null;
    return {
      'term': w.term,
      if (d?.ipa != w.ipa) 'ipa': w.ipa,
      if (d?.pos != w.pos) 'pos': w.pos,
      if (d == null || !listEquals(d.zh, w.meanings)) 'meanings': w.meanings,
      if (d?.def != w.definition) 'definition': w.definition,
      if (d?.ex != w.example) 'example': w.example,
      if (d?.exZh != w.exampleZh) 'exampleZh': w.exampleZh,
      if (d?.lv != w.cefr) 'cefr': w.cefr,
      if (progress) ...{
        'srsLevel': w.srsLevel,
        if (w.dueDate != null) 'dueDate': dateJson(w.dueDate),
        if (w.lastReviewed != null) 'lastReviewed': dateJson(w.lastReviewed),
        'addedAt': dateJson(w.addedAt),
        if (w.favorite) 'favorite': true,
        if (!w.inMyWords) 'inMyWords': false,
        if (w.fromExam) 'fromExam': true,
        'reviewCount': w.reviewCount,
      },
    };
  }

  Map<String, dynamic> fullBackup() {
    if (_reconcileRecords()) save();
    final sorted = wordList..sort((a, b) => a.addedAt.compareTo(b.addedAt));
    return {
      'app': 'JuanGo',
      'format': 2,
      'kind': 'backup',
      'exportedAt': dateJson(DateTime.now()),
      'words': sorted.map((w) => _record(w, progress: true)).toList(),
      'lists': lists
          .map(
            (l) => {
              'name': l.name,
              'createdAt': dateJson(l.createdAt),
              'terms': wordsIn(l).map((w) => w.term).toList(),
              if (l.folderAt != null) ...{
                'folder': l.folder,
                'folderAt': dateJson(l.folderAt!),
              },
            },
          )
          .toList(),
      'logs': logs.map((l) => l.toJson()).toList(),
      'settings': AppSettings.shared.backupValues,
      if (removed.isNotEmpty) 'removed': _removedJson(),
      if (changes.isNotEmpty) 'changes': _changesJson(),
    };
  }

  List<Map<String, dynamic>> _removedJson() => [
    for (final e in removed.entries) {'term': e.key, 'at': dateJson(e.value)},
  ];

  List<Map<String, dynamic>> _changesJson() => [
    for (final c in changes.values) c.toJson(),
  ];

  // MARK: 刪除紀錄

  /// 備份裡的時間只到秒，紀錄的時間和比較也只看到秒
  static int _seconds(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;
  static bool _notAfter(DateTime a, DateTime b) => _seconds(a) <= _seconds(b);
  static DateTime _now() =>
      DateTime.fromMillisecondsSinceEpoch(_seconds(ServerClock.now()) * 1000);

  /// 現在；比 [after]（被拿掉的字或清單的建立時間）早的話用它，不同裝置時鐘不準時紀錄一樣蓋得到
  static DateTime _nowOr(DateTime? after) {
    final now = _now();
    return after == null || _notAfter(after, now)
        ? now
        : DateTime.fromMillisecondsSinceEpoch(_seconds(after) * 1000);
  }

  void _markRemoved(Word w) => removed[w.term] = _nowOr(w.addedAt);

  void _mark(
    String kind,
    bool on, {
    String term = '',
    String list = '',
    DateTime? after,
  }) {
    var at = _nowOr(after);
    // 這台裝置上新的變動一定比它取代的那筆新（同一秒內改兩次也分得出先後）
    final had = changes[SyncChange.keyFor(kind, term: term, list: list)];
    if (had != null && _notAfter(at, had.at))
      at = had.at.add(const Duration(seconds: 1));
    final c = SyncChange(kind, on, at, term: term, list: list);
    changes[c.key] = c;
  }

  /// 併進另一份紀錄，同一件事新的贏（同一秒的話，加回來的贏）
  void _mergeRecords(Map<String, dynamic> j) {
    for (final r
        in (j['removed'] as List? ?? const []).cast<Map<String, dynamic>>()) {
      final t = r['term'] as String?, at = parseDate(r['at']);
      if (t == null || at == null) continue;
      final had = removed[t];
      if (had == null || at.isAfter(had)) removed[t] = at;
    }
    for (final r
        in (j['changes'] as List? ?? const []).cast<Map<String, dynamic>>()) {
      final c = SyncChange.fromJson(r);
      if (c == null) continue;
      final had = changes[c.key];
      if (had == null ||
          !_notAfter(c.at, had.at) ||
          (c.on && !had.on && _notAfter(had.at, c.at)))
        changes[c.key] = c;
    }
  }

  /// 紀錄寫著拿掉了、這台裝置上卻還在的（之後又加回來了），以這台裝置為準。有改到東西回傳 true
  bool _reconcileRecords() {
    var changed = false;
    for (final e in removed.entries) {
      final w = word(e.key);
      if (w != null && _notAfter(w.addedAt, e.value)) {
        w.addedAt = e.value.add(const Duration(seconds: 1));
        changed = true;
      }
    }
    for (final c in changes.values.toList()) {
      if (c.on) continue;
      final w = c.term.isEmpty ? null : word(c.term);
      final named = lists.where((l) => l.name == c.list);
      final back = switch (c.kind) {
        'fav' => w?.favorite == true,
        'my' => w?.inMyWords == true,
        'in' => w != null && named.any((l) => w.lists.contains(l.id)),
        'list' => named.isNotEmpty,
        _ => false,
      };
      if (back) {
        _mark(c.kind, true, term: c.term, list: c.list);
        changed = true;
      }
    }
    return changed;
  }

  /// 照紀錄把拿掉的東西拿掉（刪掉的字另外處理）。紀錄之後才加的字和清單不受影響
  void _applyRecords() {
    for (final c in changes.values) {
      if (c.on) continue;
      switch (c.kind) {
        case 'list':
          for (final l
              in lists
                  .where(
                    (l) => l.name == c.list && _notAfter(l.createdAt, c.at),
                  )
                  .toList()) {
            lists.remove(l);
            for (final w in words) {
              w.lists.remove(l.id);
            }
          }
        case 'progress':
          logs.removeWhere((l) => _notAfter(l.date, c.at));
          if (mistakeReport case final r? when _notAfter(r.date, c.at)) {
            mistakeReport = null;
            mistakeRound += 1;
          }
          for (final w in words) {
            final at = w.lastReviewed;
            if (at != null && _notAfter(at, c.at)) _resetWord(w);
          }
        default:
          final w = word(c.term);
          if (w == null || !_notAfter(w.addedAt, c.at)) continue;
          if (c.kind == 'fav') w.favorite = false;
          if (c.kind == 'my') w.inMyWords = false;
          if (c.kind == 'in') {
            for (final l in lists.where((l) => l.name == c.list)) {
              w.lists.remove(l.id);
            }
          }
      }
    }
  }

  /// 登入時呼叫。紀錄屬於別的帳號（或是登入前留下的）就丟掉；原本是別的帳號回傳 true
  bool attachRecords(String owner) {
    final old = recordsOwner;
    if (old == owner) return false;
    clearRecords();
    recordsOwner = owner;
    save();
    return old != null;
  }

  /// 同步成功後記下紀錄是誰的
  void claimRecords(String owner) {
    if (recordsOwner == owner) return;
    recordsOwner = owner;
    save();
  }

  void clearRecords() {
    removed.clear();
    changes.clear();
    recordsOwner = null;
    save();
  }

  Map<String, dynamic> listFile(String name, List<Word> ws) => {
    'app': 'JuanGo',
    'format': 1,
    'kind': 'list',
    'exportedAt': dateJson(DateTime.now()),
    'words': ws.map((w) => _record(w, progress: false)).toList(),
    'lists': [
      {'name': name, 'terms': ws.map((w) => w.term).toList()},
    ],
  };

  /// 寫到暫存資料夾，交給系統的分享選單
  Future<File> writeShareFile(Map<String, dynamic> f) async {
    final day = (f['exportedAt'] as String).substring(0, 10);
    final name = f['kind'] == 'backup'
        ? 'JuanGo 備份 $day'
        : '${((f['lists'] as List).first as Map)['name']} - JuanGo 清單';
    final safe = name.replaceAll(RegExp(r'[/\\:?*"<>|]'), '-');
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$safe.json');
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(f));
    return file;
  }

  /// 讀 JuanGo 的備份或清單檔；不是的話丟出中文訊息
  static BackupFile parseFile(String text) {
    Map<String, dynamic>? j;
    try {
      j = jsonDecode(text) as Map<String, dynamic>;
    } catch (_) {}
    return parseMap(j);
  }

  /// 備份檔和雲端的資料是同一種格式
  static BackupFile parseMap(Map<String, dynamic>? j) {
    if (j == null || j['app'] != 'JuanGo' || j['words'] is! List) {
      throw const FormatException('此檔案並非 JuanGo 的備份或清單檔');
    }
    if ((j['format'] as int? ?? 1) > 2)
      throw const FormatException('此檔案由較新版本的 JuanGo 建立，請先更新 App');
    // 第 2 版的備份省略了字典裡就有的內容和預設值，先補回來
    for (final raw in j['words'] as List) {
      if (raw is! Map<String, dynamic>) continue;
      final d = _dictionary(raw['term'] as String? ?? '');
      if (d != null) {
        raw.putIfAbsent('ipa', () => d.ipa);
        raw.putIfAbsent('pos', () => d.pos);
        raw.putIfAbsent('meanings', () => List.of(d.zh));
        raw.putIfAbsent('definition', () => d.def);
        raw.putIfAbsent('example', () => d.ex);
        raw.putIfAbsent('exampleZh', () => d.exZh);
        raw.putIfAbsent('cefr', () => d.lv);
      }
      if (raw['addedAt'] != null) {
        raw.putIfAbsent('favorite', () => false);
        raw.putIfAbsent('inMyWords', () => true);
      }
    }
    return BackupFile(j);
  }

  /// 合併進這台裝置；同一個字保留最近複習過的進度。
  /// sync（雲端同步）時，別台裝置刪掉的這裡也刪；匯入檔案時不刪任何東西。
  /// only：分享清單裡放得進免費版上限的字（null 是全部）
  String restore(
    BackupFile f, {
    bool settings = true,
    Set<String>? only,
    bool sync = false,
  }) {
    final isBackup = f.isBackup;
    var added = 0, updated = 0;
    if (sync) {
      _reconcileRecords();
      _mergeRecords(f.json);
      for (final e in removed.entries) {
        final w = word(e.key);
        if (w != null && _notAfter(w.addedAt, e.value))
          _byTerm.remove(w.term.toLowerCase());
      }
    }
    void applyProgress(Map<String, dynamic> r, Word w) {
      w.srsLevel = r['srsLevel'] as int? ?? w.srsLevel;
      w.dueDate = parseDate(r['dueDate']);
      w.lastReviewed = parseDate(r['lastReviewed']);
      w.reviewCount = r['reviewCount'] as int? ?? w.reviewCount;
    }

    for (final raw in f.json['words'] as List) {
      final r = raw as Map<String, dynamic>;
      final term = r['term'] as String? ?? '';
      if (term.isEmpty || (only != null && !only.contains(term))) continue;
      final gone = sync ? removed[term] : null;
      if (gone != null &&
          word(term) == null &&
          _notAfter(parseDate(r['addedAt']) ?? DateTime(1970), gone))
        continue;
      final meanings =
          (r['meanings'] as List?)?.cast<String>() ?? const <String>[];
      final e = word(term);
      if (e != null) {
        if (e.meanings.isEmpty) e.meanings = List.of(meanings);
        if (e.pos.isEmpty) e.pos = r['pos'] as String? ?? '';
        if (e.definition.isEmpty)
          e.definition = r['definition'] as String? ?? '';
        if (e.example.isEmpty) {
          e.example = r['example'] as String? ?? '';
          e.exampleZh = r['exampleZh'] as String? ?? '';
        }
        if (e.ipa.isEmpty) e.ipa = r['ipa'] as String? ?? '';
        final theirs = parseDate(r['lastReviewed']) ?? DateTime(1970);
        if (isBackup && theirs.isAfter(e.lastReviewed ?? DateTime(1970))) {
          applyProgress(r, e);
          updated += 1;
        }
        if (r['favorite'] == true) e.favorite = true;
        if (isBackup && r['fromExam'] == true) e.fromExam = true;
        if (r['inMyWords'] == true || !isBackup) e.inMyWords = true;
      } else {
        final w = Word(
          term: term,
          ipa: r['ipa'] as String? ?? '',
          pos: r['pos'] as String? ?? '',
          meanings: List.of(meanings),
          definition: r['definition'] as String? ?? '',
          example: r['example'] as String? ?? '',
          exampleZh: r['exampleZh'] as String? ?? '',
          cefr: r['cefr'] as String? ?? '—',
        );
        if (isBackup) {
          applyProgress(r, w);
          w.addedAt = parseDate(r['addedAt']) ?? w.addedAt;
          w.favorite = r['favorite'] as bool? ?? false;
          w.inMyWords = r['inMyWords'] as bool? ?? true;
          w.fromExam = r['fromExam'] as bool? ?? false;
        }
        _byTerm[term.toLowerCase()] = w;
        added += 1;
      }
    }

    for (final raw in f.json['lists'] as List? ?? const []) {
      final r = raw as Map<String, dynamic>;
      final name = r['name'] as String? ?? '';
      final terms = (r['terms'] as List?)?.cast<String>() ?? const <String>[];
      if (WordList.builtInNames.contains(name)) {
        for (final t in terms) {
          final w = word(t);
          if (w == null) continue;
          if (name == '喜歡') {
            w.favorite = true;
          } else {
            w.inMyWords = true;
          }
        }
        continue;
      }
      final matches = lists.where((l) => l.name == name);
      final l = matches.isNotEmpty
          ? matches.first
          : createList(name, createdAt: parseDate(r['createdAt']));
      final at = parseDate(r['folderAt']);
      if (at != null && (l.folderAt == null || at.isAfter(l.folderAt!))) {
        l.folder = r['folder'] as String? ?? '';
        l.folderAt = at;
      }
      for (final t in terms) {
        if (only != null && !only.contains(t)) continue;
        word(t)?.lists.add(l.id);
      }
    }

    var logCount = 0;
    final incoming = f.json['logs'] as List?;
    if (incoming != null && incoming.isNotEmpty) {
      String key(String t, DateTime d) =>
          '$t|${d.millisecondsSinceEpoch ~/ 1000}';
      final have = logs.map((l) => key(l.term, l.date)).toSet();
      final reset = sync ? changes[SyncChange.keyFor('progress')] : null;
      for (final raw in incoming) {
        final l = ReviewLog.fromJson(raw as Map<String, dynamic>);
        // 重設進度之前的紀錄不收回來
        if (reset != null && !reset.on && _notAfter(l.date, reset.at)) continue;
        if (have.add(key(l.term, l.date))) {
          logs.add(l);
          logCount += 1;
        }
      }
      logs.sort((a, b) => a.date.compareTo(b.date));
    }

    if (sync) {
      _applyRecords();
    } else {
      // 自己匯入的檔案：裡面有的就是要拿回來，之後同步也不能再拿掉
      final reset = changes[SyncChange.keyFor('progress')];
      if (isBackup &&
          reset != null &&
          !reset.on &&
          (incoming ?? const []).any((l) {
            final at = parseDate((l as Map)['date']);
            return at != null && _notAfter(at, reset.at);
          }))
        _mark('progress', true);
      if (isBackup) {
        for (final r in f.json['changes'] as List? ?? const []) {
          final c = SyncChange.fromJson(r as Map<String, dynamic>);
          if (c != null && c.kind == 'folder' && c.on)
            _markFolder(c.list, true);
        }
      }
      _reconcileRecords();
    }

    final s = f.json['settings'];
    if (isBackup && settings && s is Map<String, dynamic>)
      AppSettings.shared.applyBackup(s);
    save();

    return [
      '新增 $added 個單字',
      if (updated > 0) '更新 $updated 個單字的進度',
      if (logCount > 0) '還原 $logCount 筆複習紀錄',
      if (!isBackup && f.listName != null) '加入清單「${f.listName}」',
    ].join('，');
  }
}

class BackupFile {
  BackupFile(this.json);
  final Map<String, dynamic> json;

  bool get isBackup => json['kind'] == 'backup';
  int get wordCount => (json['words'] as List).length;
  int get listCount => (json['lists'] as List? ?? const []).length;
  int get logCount => (json['logs'] as List? ?? const []).length;
  String? get listName {
    final l = json['lists'] as List?;
    return l == null || l.isEmpty ? null : (l.first as Map)['name'] as String?;
  }

  String get title {
    if (!isBackup) return '單字清單「${listName ?? '未命名'}」';
    final d = parseDate(json['exportedAt']);
    return d == null
        ? 'JuanGo 備份'
        : 'JuanGo 備份（${d.year}/${d.month}/${d.day} ${hourMinute(d)}）';
  }

  String get summary => [
    '$wordCount 個單字',
    if (listCount > 0) '$listCount 個清單',
    if (logCount > 0) '$logCount 筆複習紀錄',
  ].join('、');
}
