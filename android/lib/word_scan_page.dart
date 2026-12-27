// 圈選單字頁（照 iOS 的 ScanView）：照片放在墨線框裡，符合條件的字畫橘色虛線框。
// 點單字或用手指畫圈選取，兩指放大。底部是找字條件、篩選，和「選取黃框／看清單」。
// 單字統整頁會照頁面印的詞性和中文加入。

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'dictionary.dart';
import 'ink.dart';
import 'models.dart';
import 'sense_views.dart';
import 'senses.dart';
import 'scan_check.dart';
import 'services.dart';
import 'settings.dart';
import 'sf_icons.dart';
import 'sheets.dart';
import 'store.dart';
import 'textbook_pages.dart' show TBStyle;
import 'textbook_structure.dart';
import 'theme.dart';
import 'widgets.dart';
import 'word_quota.dart';
import 'word_scan.dart';
import 'word_translator.dart';

const _posNames = {
  'n.': '名詞',
  'v.': '動詞',
  'adj.': '形容詞',
  'adv.': '副詞',
  'prep.': '介系詞',
  'conj.': '連接詞',
  'pron.': '代名詞',
};

/// 篩選條件（iOS 的 ScanFilter）
class ScanFilter {
  ScanFilter({
    this.min = 1,
    this.max = 6,
    Set<String>? pos,
    this.onlyNew = true,
    this.offList = false,
  }) : pos = pos ?? {};
  int min, max;
  Set<String> pos;
  bool onlyNew;

  /// 也找大考字表以外的字
  bool offList;

  ScanFilter copy() => ScanFilter(
    min: min,
    max: max,
    pos: {...pos},
    onlyNew: onlyNew,
    offList: offList,
  );

  bool accepts(ScanWord w, bool Function(String) saved) {
    if (Candidates.stopwords.contains(w.key)) return false;
    final e = w.entry;
    if (e == null) {
      return offList && w.text.length >= 3 && !(onlyNew && saved(w.key));
    }
    // 國中小、多益那些字沒有大考等級，算課外字
    final lv = int.tryParse(e.lv);
    if (lv == null ? !offList : lv < min || lv > max) return false;
    if (pos.isNotEmpty && !w.usedAs.any(pos.contains)) return false;
    return !(onlyNew && saved(e.w));
  }

  String get summary => [
    min == max ? '第$min級' : '第$min–$max級',
    if (pos.isNotEmpty)
      (pos.toList()..sort()).map((x) => _posNames[x] ?? x).join('/'),
    if (onlyNew) '未加入',
    if (offList) '含課外字',
  ].join('・');
}

enum ScanAction { selectMatches, clear, selectAll, keepSelection, phrases }

/// 一句條件的意思：新的篩選，和要選取還是清除（iOS 的 InstructionParser）。看不懂回傳 null
({ScanFilter filter, ScanAction action, List<String> words})? parseInstruction(
  String raw,
  ScanFilter current,
  List<ScanWord> tokens,
) {
  final s = raw.toLowerCase().replaceAll(' ', '');
  bool has(List<String> keys) => keys.any(s.contains);
  final f = current.copy();
  var understood = false;
  var action = ScanAction.selectMatches;

  if (has(['清除', '全不選', '取消全部', '取消選取', 'clear', 'none'])) {
    return (filter: f, action: ScanAction.clear, words: const []);
  }

  if (has(['片語', 'phrase'])) {
    return (filter: f, action: ScanAction.phrases, words: const []);
  }

  // 等級：3-5級、3到5級、4級以上、第5級、3級以下
  const digits = {
    '1': 1, '2': 2, '3': 3, '4': 4, '5': 5, '6': 6, //
    '一': 1, '二': 2, '兩': 2, '三': 3, '四': 4, '五': 5, '六': 6,
  };
  final nums = [
    for (var i = 0; i < s.length; i++)
      if (digits[s[i]] case final n?) (n, i),
  ];
  if (has(['級', 'level', 'lv']) && nums.isNotEmpty) {
    if (nums.length >= 2) {
      f.min = math.min(nums[0].$1, nums[1].$1);
      f.max = math.max(nums[0].$1, nums[1].$1);
    } else {
      final (n, at) = nums.first;
      final tail = s.substring(at + 1);
      final up = ['以上', '+', 'up'].any(tail.contains);
      final down = ['以下', '以內'].any(tail.contains);
      f.min = down ? 1 : n;
      f.max = up ? 6 : n;
    }
    understood = true;
  }
  void range(int a, int b) {
    f.min = a;
    f.max = b;
    understood = true;
  }

  if (has(['難', '進階', '高級', 'hard', 'difficult'])) range(5, 6);
  if (has(['簡單', '基礎', '國中', 'easy', 'basic'])) range(1, 2);
  if (!understood && has(['中等', '中級', '高中'])) range(3, 4);
  if (has(['所有等級', '不限等級', '全部等級', '7000', '6000', '學測'])) range(1, 6);

  const posWords = [
    ('名詞', 'n.'), ('noun', 'n.'), ('動詞', 'v.'), ('verb', 'v.'), //
    ('形容詞', 'adj.'), ('adjective', 'adj.'), ('副詞', 'adv.'), //
    ('adverb', 'adv.'), ('介系詞', 'prep.'), ('介詞', 'prep.'), //
    ('連接詞', 'conj.'), ('代名詞', 'pron.'),
  ];
  final pos = {
    for (final (word, code) in posWords)
      if (s.contains(word) &&
          !(word == '名詞' && s.contains('代名詞')) &&
          !(word == 'verb' && s.contains('adverb')))
        code,
  };
  if (pos.isNotEmpty) {
    f.pos = pos;
    understood = true;
  }
  if (has(['所有詞性', '不限詞性'])) {
    f.pos = {};
    understood = true;
  }

  if (has(['包含已加入', '包括已加入', '含已加入', '已經加入的也', '不管有沒有加入'])) {
    f.onlyNew = false;
    understood = true;
  } else if (has(['沒學過', '還沒加入', '未加入', '沒加入', '新的', '不會', '生字', 'new'])) {
    f.onlyNew = true;
    understood = true;
  }

  if (has(['課外', '不在字典', '字典外', '其他字', '所有字', '全部的字', 'everyword'])) {
    f.offList = true;
    understood = true;
  }
  if (has(['只要字典', '只要7000', '只要學測', '字典裡'])) {
    f.offList = false;
    understood = true;
  }

  if (!understood && has(['全部', '全選', '都選', '所有', 'all'])) {
    action = ScanAction.selectAll;
    understood = true;
  }
  if (understood) return (filter: f, action: action, words: const []);

  // 直接點名照片上的字：「選 abandon 和 rescue」
  final present = {for (final t in tokens) t.text.toLowerCase()};
  final named = [
    for (final m in RegExp('[a-z]{2,}').allMatches(raw.toLowerCase()))
      if (present.contains(m[0])) m[0]!,
  ];
  return named.isEmpty
      ? null
      : (filter: current, action: ScanAction.keepSelection, words: named);
}

/// 圈選頁和「看清單」共用的狀態
class ScanModel extends ChangeNotifier {
  ScanModel(this.result, this.filter) {
    for (final g in result.glossary) {
      page.putIfAbsent(g.term, () => _repaired(g));
    }
    page.keys.forEach(_check);
    for (final ph in result.phrases) {
      phrases.putIfAbsent(ph.term, () => ph);
    }
  }
  final ScanResult result;
  ScanFilter filter;

  /// 選取的字，照選的順序
  final selected = <String>[];

  /// 單字統整頁：頁面自己寫的詞性和中文，鍵是頁面上印的字
  /// （印 approximately 就是 approximately，不會變成字典的 approximate）
  final page = <String, GlossaryEntry>{};

  /// 照片上的片語，鍵是加入時的寫法
  final phrases = <String, ScanPhrase>{};

  /// 可疑的字（ScanCheck），等使用者確認；確認過就拿掉
  final issues = <String, ScanIssue>{};

  /// 使用者改過拼字的：照片上讀到的 → 改成的，點照片上的字才對得到
  final _renamed = <String, String>{};
  String current(String key) => _renamed[key] ?? key;

  List<String> get unconfirmed => [
    for (final k in selected)
      if (issues.containsKey(k)) k,
  ];

  void _check(String key) {
    final g = page[key];
    final issue = g == null ? null : ScanCheck.issue(g);
    if (issue != null) issues[key] = issue;
  }

  void keep(String key) => change(() => issues.remove(key));

  /// 照建議改
  void accept(String key) => change(() {
    final issue = issues.remove(key), g = page[key];
    if (issue == null || g == null) return;
    if (issue.kind == ScanIssueKind.pos) {
      page[key] = GlossaryEntry(g.term, issue.suggestion, g.meanings);
      return;
    }
    final now = issue.suggestion;
    page.remove(key);
    _renamed.updateAll((_, to) => to == key ? now : to);
    _renamed[key] = now;
    if (phrases.remove(key) case final ph?) {
      phrases.putIfAbsent(
        now,
        () => ScanPhrase(now, ph.boxes, meaning: ph.meaning),
      );
    }
    // 頁面上本來就有這個字：留原本那筆
    if (!page.containsKey(now)) {
      page[now] = _repaired(
        GlossaryEntry(now, g.pos, g.meanings, otherPos: g.otherPos),
      );
      _check(now);
    }
    final i = selected.indexOf(key);
    if (i < 0) return;
    if (selected.contains(now)) {
      selected.removeAt(i);
    } else {
      selected[i] = now;
    }
  });

  /// 單字統整頁上選的是頁面印的字，點照片時要對到同一個鍵，才不會同一個字選兩次
  String keyOf(ScanWord w) {
    final printed = current(w.text.toLowerCase());
    return page.containsKey(printed) ? printed : w.key;
  }

  /// 點到片語裡的字：先選片語，再點一次改選那個單字，再點一次取消。回傳要告訴使用者的話
  String? tapPhrase(ScanPhrase ph, ScanWord? w) {
    final term = current(ph.term);
    final word = w == null ? null : keyOf(w);
    if (selected.contains(term)) {
      change(() {
        selected.remove(term);
        if (word != null && !selected.contains(word)) selected.add(word);
      });
      return word == null ? '已取消「$term」' : '改選單字「$word」';
    }
    if (word != null && selected.contains(word)) {
      toggle(word);
      return '已取消「$word」';
    }
    toggle(term);
    return word == null ? '已選片語「$term」' : '已選片語「$term」，再點一次改選「$word」';
  }

  /// 字典沒有的字的翻譯；null 是翻譯失敗，沒有這個鍵是還沒翻
  final translated = <String, String?>{};
  bool _translating = false;
  bool _gone = false;

  bool saved(String term) => AppStore.shared.word(term)?.inMyWords ?? false;
  bool accepts(ScanWord w) => filter.accepts(w, saved);
  Set<String> get matches => {
    for (final w in result.words)
      if (accepts(w)) current(w.key),
  };

  /// 字典裡拼法完全一樣的字
  static DictEntry? exact(String term) {
    final e = Dict.lookup(term);
    return e?.w == term ? e : null;
  }

  DictEntry? entry(String key) =>
      page.containsKey(key) || phrases.containsKey(key)
      ? exact(key)
      : Dict.lookup(key);

  /// 頁面沒有解釋的片語：片語表的意思
  DictEntry? phraseEntry(String key) {
    final ph = page.containsKey(key) ? null : phrases[key];
    return ph == null ? null : exact(key) ?? DictEntry.custom(key, ph.meaning);
  }

  /// 辨識常漏掉行尾的「的」（有能力的 → 有能力）：字典有這個意思就補回來
  static GlossaryEntry _repaired(GlossaryEntry g) {
    final e = exact(g.term);
    if (e == null) return g;
    return GlossaryEntry(
      g.term,
      g.pos,
      Dict.repairMisread([
        for (final m in g.meanings) e.zh.contains('$m的') ? '$m的' : m,
      ], g.term),
      otherTerms: g.otherTerms,
      otherPos: g.otherPos,
    );
  }

  void change(VoidCallback f) {
    f();
    notifyListeners();
  }

  void toggle(String key) => change(
    () => selected.contains(key) ? selected.remove(key) : selected.add(key),
  );

  void select(Iterable<String> keys) => change(() {
    selected
      ..clear()
      ..addAll({...keys});
  });

  /// 頁面和字典都沒有解釋的字：用 AI 翻譯補
  Future<void> translateUnknown() async {
    if (_translating || !AppSettings.shared.aiTranslate) return;
    _translating = true;
    for (final key in selected.toList()) {
      if (page.containsKey(key) ||
          translated.containsKey(key) ||
          (phraseEntry(key)?.zh.isNotEmpty ?? false) ||
          Dict.lookup(key) != null) {
        continue;
      }
      translated[key] = (await WordTranslator.meaning(key))?.text;
      if (_gone) return;
      notifyListeners();
    }
    _translating = false;
  }

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }
}

class ScanWordsPage extends StatefulWidget {
  const ScanWordsPage({
    super.key,
    required this.result,
    this.destination,
    this.onDone,
  });
  final ScanResult result;

  /// 一開始選的清單（null 是我的單字），在這一頁還可以換
  final WordList? destination;

  /// 加入後回報加了幾個字（呼叫端跳「已加入 N 個單字」）
  final ValueChanged<int>? onDone;

  @override
  State<ScanWordsPage> createState() => _ScanWordsPageState();
}

/// iOS 的 examples：點了就當成指令執行
const _examples = ['片語', '第4級以上', '只要動詞', '難的字', '包含已加入', '全部選取', '清除'];

class _ScanWordsPageState extends State<ScanWordsPage> {
  // 1 級的字高中生都會，從 2 級或使用者的等級開始找
  late final _m = ScanModel(
    widget.result,
    ScanFilter(min: math.max(2, int.tryParse(AppSettings.shared.level) ?? 2)),
  );
  final _instr = TextEditingController();
  late WordList? _dest = widget.destination;
  final _focus = FocusNode();

  String? _flash;
  Timer? _flashTimer;

  // 照片的縮放和手勢
  Size _view = Size.zero, _fit = Size.zero;
  double _zoom = 1, _baseZoom = 1;
  Offset _pan = Offset.zero, _basePan = Offset.zero;
  Offset _pinchAt = Offset.zero;
  double _pinchSpan = 1;
  final _fingers = <int, Offset>{};
  bool _pinched = false;
  List<Offset> _lasso = [];

  @override
  void initState() {
    super.initState();
    if (_m.page.isEmpty) return;
    // 單字統整頁：整頁的字都選起來，打開清單讓使用者確認
    _m.selected.addAll(_m.page.keys);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _say('單字統整頁：帶入 ${_m.page.length} 個字的詞性與中文');
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (mounted) _showList();
    });
  }

  @override
  void dispose() {
    _flashTimer?.cancel();
    _instr.dispose();
    _focus.dispose();
    _m.dispose();
    super.dispose();
  }

  void _say(String text) {
    if (!mounted) return;
    setState(() => _flash = text);
    _flashTimer?.cancel();
    _flashTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _flash = null);
    });
  }

  Set<String> get _freshPhrases => {
    for (final ph in widget.result.phrases)
      if (_m.current(ph.term) case final term
          when !(_m.filter.onlyNew && _m.saved(term)))
        term,
  };

  // MARK: 找字條件

  void _run([String? example]) {
    final raw = (example ?? _instr.text).trim();
    if (raw.isEmpty) return;
    _focus.unfocus();
    final cmd = parseInstruction(raw, _m.filter, widget.result.words);
    if (cmd == null) return _say('無法理解，可嘗試「第4級以上」「名詞」「還沒加入的」');
    _instr.clear();
    switch (cmd.action) {
      case ScanAction.clear:
        _m.select(const []);
        _say('已清除選取');
      case ScanAction.selectAll:
        _m.filter.offList = true;
        _m.select([..._m.matches, ..._freshPhrases]);
        _say('已選取 ${_m.selected.length} 個字');
      case ScanAction.phrases:
        final keys = _freshPhrases;
        _m.select([..._m.selected, ...keys]);
        _say(
          keys.isNotEmpty
              ? '已選取 ${keys.length} 個片語'
              : widget.result.phrases.isEmpty
              ? '照片上沒有找到片語'
              : '照片上的片語都已加入',
        );
      case ScanAction.keepSelection:
        final keys = {
          for (final w in widget.result.words)
            if (cmd.words.contains(w.text.toLowerCase())) w.key,
        };
        _m.select([..._m.selected, ...keys]);
        _say('已選取 ${keys.join(', ')}');
      case ScanAction.selectMatches:
        _m.filter = cmd.filter;
        _m.select(_m.matches);
        _say(
          _m.selected.isEmpty
              ? '沒有符合「${_m.filter.summary}」的單字'
              : '找到 ${_m.selected.length} 個：${_m.filter.summary}',
        );
    }
  }

  List<MenuEntry> _filterEntries() {
    final f = _m.filter;
    MenuEntry level(bool lowest) => MenuEntry.custom(
      extent: 44,
      child: (refresh) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Segmented<int>(
          height: 34,
          items: [for (var n = 1; n <= 6; n++) (n, '$n')],
          value: lowest ? f.min : f.max,
          onChanged: (v) {
            _m.change(() {
              lowest ? f.min = v : f.max = v;
              // 最低不能高過最高，另一邊跟著動
              if (f.min > f.max) lowest ? f.max = v : f.min = v;
            });
            refresh();
          },
        ),
      ),
    );
    MenuEntry toggle(String title, bool value, ValueChanged<bool> set) =>
        MenuEntry.custom(
          extent: 48,
          child: (refresh) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(title, style: ts(F.sub)),
                  ),
                ),
                const SizedBox(width: 8),
                Switch(
                  value: value,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onChanged: (v) {
                    _m.change(() => set(v));
                    refresh();
                  },
                ),
              ],
            ),
          ),
        );
    return [
      const MenuEntry('最低等級', header: true),
      level(true),
      const MenuEntry('最高等級', header: true),
      level(false),
      const MenuEntry('詞性', header: true),
      for (final p in const ['n.', 'v.', 'adj.', 'adv.'])
        MenuEntry(
          _posNames[p]!,
          checked: f.pos.contains(p),
          keepOpen: true,
          onTap: () => _m.change(
            () => f.pos.contains(p) ? f.pos.remove(p) : f.pos.add(p),
          ),
        ),
      toggle('僅尋找尚未加入的單字', f.onlyNew, (v) => f.onlyNew = v),
      toggle('包含 7000 單以外的單字', f.offList, (v) => f.offList = v),
    ];
  }

  // MARK: 照片上的手勢

  /// 照片區的座標 → 照片（沒放大時）的座標
  Offset _onPhoto(Offset p) =>
      (p - _view.center(Offset.zero) - _pan) / _zoom + _fit.center(Offset.zero);

  Rect _onFit(Rect box) => Rect.fromLTWH(
    box.left * _fit.width,
    box.top * _fit.height,
    box.width * _fit.width,
    box.height * _fit.height,
  );
  Rect _rect(ScanWord w) => _onFit(w.box);

  /// 放大後的照片要蓋滿照片區，不能拖到外面
  Offset _clamp(Offset p) {
    final x = math.max(0.0, (_fit.width * _zoom - _view.width) / 2);
    final y = math.max(0.0, (_fit.height * _zoom - _view.height) / 2);
    return Offset(p.dx.clamp(-x, x), p.dy.clamp(-y, y));
  }

  (Offset, double) get _two {
    final [a, b, ...] = _fingers.values.toList();
    return ((a + b) / 2 - _view.center(Offset.zero), (a - b).distance);
  }

  void _down(PointerDownEvent e) {
    _focus.unfocus();
    _fingers[e.pointer] = e.localPosition;
    if (_fingers.length == 1) {
      _pinched = false;
      setState(() => _lasso = [_onPhoto(e.localPosition)]);
    } else if (_fingers.length == 2) {
      final (at, span) = _two;
      setState(() {
        _pinched = true;
        _lasso = [];
        _baseZoom = _zoom;
        _basePan = _pan;
        _pinchAt = at;
        _pinchSpan = math.max(span, 1);
      });
    }
  }

  void _move(PointerMoveEvent e) {
    if (!_fingers.containsKey(e.pointer)) return;
    _fingers[e.pointer] = e.localPosition;
    if (_fingers.length == 2) {
      final (at, span) = _two;
      setState(() {
        _zoom = (_baseZoom * span / _pinchSpan).clamp(1.0, 5.0);
        _pan = _clamp(at - (_pinchAt - _basePan) * (_zoom / _baseZoom));
      });
    } else if (!_pinched && _lasso.isNotEmpty) {
      final p = _onPhoto(e.localPosition);
      if ((p - _lasso.last).distance > 3 / _zoom) {
        setState(() => _lasso.add(p));
      }
    }
  }

  void _up(PointerEvent e) {
    if (_fingers.remove(e.pointer) == null) return;
    if (_pinched) {
      if (_fingers.length < 2 && _zoom < 1.05) _resetZoom();
      return;
    }
    final path = _lasso;
    setState(() => _lasso = []);
    if (e is PointerCancelEvent || path.isEmpty) return;
    // 畫一圈會回到起點，所以量走過的長度
    var travelled = 0.0;
    for (var i = 1; i < path.length; i++) {
      travelled += (path[i] - path[i - 1]).distance;
    }
    travelled * _zoom < 12 ? _tap(path.first) : _circle(path);
  }

  void _resetZoom() => setState(() {
    _zoom = 1;
    _pan = Offset.zero;
  });

  void _tap(Offset p) {
    double away(Rect r) => Offset(
      math.max(math.max(r.left - p.dx, 0), p.dx - r.right),
      math.max(math.max(r.top - p.dy, 0), p.dy - r.bottom),
    ).distance;
    ScanWord? hit;
    ScanPhrase? phrase;
    var best = 14 / _zoom, near = best;
    for (final w in widget.result.words) {
      final d = away(_rect(w));
      if (d < best) {
        best = d;
        hit = w;
      }
    }
    for (final ph in widget.result.phrases) {
      for (final box in ph.boxes) {
        final d = away(_onFit(box));
        if (d < near) {
          near = d;
          phrase = ph;
        }
      }
    }
    // 旁邊的單字比較近就選單字；點在片語上才選片語
    if (phrase != null && near <= best) {
      if (_m.tapPhrase(phrase, best <= near ? hit : null) case final text?) {
        _say(text);
      }
    } else if (hit != null) {
      _m.toggle(_m.keyOf(hit));
    } else {
      return;
    }
    Feedback2.light();
  }

  void _circle(List<Offset> points) {
    if (points.length < 3) return;
    final area = Path()..addPolygon(points, true);
    final inside = [
      for (final w in widget.result.words)
        if (area.contains(_rect(w).center)) w,
    ];
    final phrases = [
      for (final ph in widget.result.phrases)
        if (ph.boxes.every((b) => area.contains(_onFit(b).center))) ph,
    ];
    bool inPhrase(ScanWord w) =>
        phrases.any((ph) => ph.boxes.any((b) => b.contains(w.box.center)));
    // 圈到整句時只選字典有的字，不選 the、is；整個片語都圈到就選片語，不拆開
    final keys = {
      for (final ph in phrases) _m.current(ph.term),
      for (final w in inside)
        if (!inPhrase(w) &&
            (inside.length <= 2 ||
                w.entry != null && !Candidates.stopwords.contains(w.key)))
          _m.keyOf(w),
    };
    if (keys.isEmpty) return;
    final fresh = keys.where((k) => !_m.selected.contains(k)).toList();
    if (fresh.isEmpty) {
      _m.change(() => _m.selected.removeWhere(keys.contains));
      _say('取消選取 ${keys.length} 個');
    } else {
      _m.change(() => _m.selected.addAll(fresh));
      _say(
        phrases.isEmpty ? '圈到 ${fresh.length} 個字' : '圈到 ${fresh.length} 個（含片語）',
      );
    }
    Feedback2.light();
  }

  // MARK: 加入

  void _add() {
    final unsure = _m.unconfirmed;
    if (unsure.isEmpty) return _addAll();
    unawaited(
      showAlert(
        context,
        '${unsure.length} 個單字尚未確認',
        message: ScanCheck.summary(unsure),
        actions: [
          AlertAction('仍要加入', onTap: _addAll),
          AlertAction('查看', bold: true, onTap: () => unawaited(_showList())),
        ],
      ),
    );
  }

  void _addAll() {
    final entries = [
      for (final k in _m.selected)
        ScanModel.exact(k) ??
            _m.phraseEntry(k) ??
            Dict.lookup(k) ??
            DictEntry.custom(k, ''),
    ];
    addWithinQuota(
      context,
      entries,
      () => unawaited(_commit()),
      toList: _dest != null,
    );
  }

  Future<void> _commit() async {
    final store = AppStore.shared;
    var added = 0;
    final unsure = <String>[];
    Word? put(DictEntry e, {List<String>? meanings}) {
      final w = store.add(e, meanings: meanings, list: _dest);
      if (w != null) added += 1;
      return w;
    }

    for (final key in _m.selected.toList()) {
      final g = _m.page[key];
      if (g == null) {
        // 對照字、頁面又沒有解釋：不猜，等使用者選
        if (SenseStore.shared.isContrast(key)) {
          unsure.add(key);
          continue;
        }
        final w = put(
          _m.phraseEntry(key) ??
              Dict.lookup(key) ??
              DictEntry.custom(key, _m.translated[key] ?? ''),
        );
        if (w != null) unawaited(WordTranslator.fill([w]));
        continue;
      }
      // 頁面自己的詞性和中文優先。字典的英文解釋和例句講的是字典的第一個意思，
      // 頁面教的是另一個意思時（book v. 預訂，不是書）就不要，才不會互相矛盾
      final d = ScanModel.exact(key);
      final first = d == null || d.zh.isEmpty ? '' : d.zh.first;
      final same =
          first.isEmpty ||
          g.meanings.any((m) => first.contains(m) || m.contains(first));
      final w = put(
        DictEntry(
          w: key,
          ipa: d?.ipa ?? '',
          pos: g.pos.isEmpty ? d?.pos ?? '' : g.pos,
          zh: g.meanings,
          def: same ? d?.def ?? '' : '',
          ex: same ? d?.ex ?? '' : '',
          exZh: same ? d?.exZh ?? '' : '',
          lv: d?.lv ?? '—',
        ),
        meanings: g.meanings,
      );
      if (w == null) continue;
      if (g.pos.isNotEmpty) w.pos = g.pos;
      if (!same) w.definition = w.example = w.exampleZh = '';
      store.save();
    }

    if (unsure.isNotEmpty) {
      Map<String, Sense>? chosen;
      if (!mounted) return;
      await presentSheet<void>(
        context,
        (_) => SenseChoiceSheet(terms: unsure, onChoose: (m) => chosen = m),
      );
      if (!mounted) return;
      if (chosen case final picked?) {
        for (final term in unsure) {
          if (picked[term] case final s?) put(s.dictEntry(term));
        }
      } else {
        // 沒有選意思就關掉：其他字已經加入，留在這一頁，只剩還沒選的
        _m.select(unsure);
        if (added > 0) _say('已加入 $added 個單字');
        return;
      }
    }
    if (!mounted) return;
    // 先關頁面再通知，提示才不會被一起關掉
    Navigator.of(context).pop();
    widget.onDone?.call(added);
  }

  Future<void> _showList() async {
    unawaited(_m.translateUnknown());
    final add = await presentSheet<bool>(
      context,
      (_) => _SelectionList(_m),
      expandable: true,
    );
    if ((add ?? false) && mounted) _add();
  }

  // MARK: 畫面

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _m,
    builder: (context, _) {
      final p = Palette.of(context);
      final media = MediaQuery.of(context);
      final barTop = media.padding.top > 0 ? media.padding.top + 8 : 16.0;
      final picked = _m.selected.length;
      // 放大的照片可以伸到底下的面板後面，但不蓋到頁首
      final photo = ClipRect(clipper: const _TopEdge(), child: _photo(p));
      return PaperBackground(
        child: Material(
          type: MaterialType.transparency,
          child: Padding(
            padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
            child: Column(
              children: [
                Container(
                  height: barTop + 52,
                  padding: EdgeInsets.fromLTRB(16, barTop, 16, 6),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Text('圈選單字', style: ts(F.headline, w: w6)),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: BarIcon(
                          icon: SFIcons.xmark,
                          label: '關閉',
                          onTap: () => Navigator.of(context).pop(),
                        ),
                      ),
                      // 選了字才出現
                      if (picked > 0)
                        Align(
                          alignment: Alignment.centerRight,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              PillButton(
                                label: '加入 $picked 個',
                                height: 44,
                                onTap: _add,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                // 手機橫放：上下放不下，照片在左、面板在右
                if (media.size.height < 500 && media.size.width > 600)
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(child: photo),
                        SizedBox(
                          width: 340,
                          child: SingleChildScrollView(child: _panel(p)),
                        ),
                      ],
                    ),
                  )
                else ...[
                  Expanded(child: photo),
                  const SizedBox(height: 8),
                  _panel(p),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _photo(Palette p) => LayoutBuilder(
    builder: (context, box) {
      _view = box.biggest;
      final size = widget.result.size;
      final k = math.min(
        (_view.width - 16) / size.width,
        (_view.height - 6) / size.height,
      );
      _fit = size * math.max(k, 0);
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: _up,
              child: OverflowBox(
                minWidth: 0,
                minHeight: 0,
                maxWidth: double.infinity,
                maxHeight: double.infinity,
                child: Transform.translate(
                  offset: _pan,
                  child: Transform.scale(
                    scale: _zoom,
                    child: SizedBox.fromSize(
                      size: _fit,
                      child: DecoratedBox(
                        decoration: inkDecoration(p, fill: p.card, radius: 26),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(25),
                          child: CustomPaint(
                            foregroundPainter: _Marks(
                              words: [
                                for (final w in widget.result.words)
                                  (_rect(w), _mark(w)),
                              ],
                              phrases: [
                                for (final ph in widget.result.phrases)
                                  for (final b in ph.boxes)
                                    (
                                      _onFit(b),
                                      _m.selected.contains(_m.current(ph.term)),
                                    ),
                              ],
                              phrase: TBStyle.color(p, 'phrase'),
                              lasso: List.of(_lasso),
                              zoom: _zoom,
                              accent: p.accent,
                            ),
                            child: Image.file(
                              File(widget.result.path),
                              fit: BoxFit.fill,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (_zoom > 1)
            Positioned(
              right: 10,
              bottom: 10,
              child: CircleBtn(
                icon: SFIcons.arrowDownRightArrowUpLeft,
                label: '還原縮放',
                size: 44,
                onTap: _resetZoom,
              ),
            ),
          if (_flash case final text?)
            Positioned(
              top: 8,
              left: 16,
              right: 16,
              child: IgnorePointer(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: inkDecoration(p, fill: p.card, radius: 20),
                    child: Text(
                      text,
                      textAlign: TextAlign.center,
                      style: ts(F.sub, w: w6, c: p.ink),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );

  _Mark _mark(ScanWord w) {
    final on =
        _m.selected.contains(w.key) ||
        _m.selected.contains(_m.current(w.text.toLowerCase()));
    return on
        ? _Mark.picked
        : _m.accepts(w)
        ? _Mark.match
        : _Mark.none;
  }

  Widget _panel(Palette p) {
    final picked = _m.selected.length;
    final matches = _m.matches;
    final canPick = picked > 0 || matches.isNotEmpty;
    Widget capsule(Color fill, Widget child) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(999),
      ),
      child: child,
    );
    final foot = ts(F.foot, w: w6, c: p.accent);
    return Container(
      constraints: const BoxConstraints(maxWidth: 640),
      margin: EdgeInsets.fromLTRB(
        8,
        0,
        8,
        8 + MediaQuery.paddingOf(context).bottom,
      ),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
      decoration: inkDecoration(p, fill: p.card, radius: Radii.section),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: p.ink.withAlpha(23),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              children: [
                Icon(SFIcons.wandStars, size: 22, color: p.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _instr,
                    focusNode: _focus,
                    textInputAction: TextInputAction.go,
                    onSubmitted: (_) => _run(),
                    onChanged: (_) => setState(() {}),
                    style: ts(F.body, c: p.ink),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      hintText: '輸入要尋找的單字條件，例如「第5級以上的動詞」',
                      hintMaxLines: 1,
                      hintStyle: ts(F.body, c: p.hint),
                    ),
                  ),
                ),
                if (_instr.text.trim().isNotEmpty)
                  Tap(
                    label: '執行',
                    onTap: _run,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Text(
                        '執行',
                        style: ts(F.body, w: w6, c: p.accent),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  Builder(
                    builder: (c) => Tap(
                      label: '篩選：${_m.filter.summary}',
                      onTap: () =>
                          showAppMenu(c, const [], live: _filterEntries),
                      child: capsule(
                        p.accent.withAlpha(64),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              SFIcons.lineHorizontal3DecreaseCircleFill,
                              size: 15,
                              color: p.accent,
                            ),
                            const SizedBox(width: 6),
                            Text(_m.filter.summary, style: foot),
                          ],
                        ),
                      ),
                    ),
                  ),
                  for (final ex in _examples)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Tap(
                        label: ex,
                        onTap: () => _run(ex),
                        child: capsule(
                          p.ink.withAlpha(23),
                          Text(ex, style: foot),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          // 選到的字加入哪個清單
          DestinationRow(_dest, (l) => setState(() => _dest = l)),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Tap(
                  label: '看清單',
                  onTap: _showList,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        picked == 0 ? '點按單字、片語或畫圈選取' : '已選 $picked 個',
                        style: ts(F.headline, w: w6, c: p.ink),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        picked == 0
                            ? '黃色虛線框：符合「${_m.filter.summary}」的 ${matches.length} 個字'
                            : _m.selected.take(6).join(', ') +
                                  (picked > 6 ? '…' : ''),
                        style: ts(F.cap, c: p.sec),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Opacity(
                opacity: canPick ? 1 : .5,
                child: PillButton(
                  height: 36,
                  fill: p.accent,
                  fg: p.onAccent,
                  semantic: picked == 0 ? '選取黃框' : '看清單',
                  onTap: !canPick
                      ? null
                      : picked > 0
                      ? _showList
                      : () {
                          _m.select(matches);
                          _say('已選取 ${matches.length} 個字');
                        },
                  child: Text(
                    picked == 0 ? '選取黃框' : '看清單',
                    style: ts(F.sub, w: w6, c: p.onAccent),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 「看清單」：選了哪些字、意思是什麼，往左滑可以拿掉。按「加入」回傳 true
class _SelectionList extends StatelessWidget {
  const _SelectionList(this.m);
  final ScanModel m;

  String _meaning(String key) {
    if (m.page[key] case final g?) return g.meanings.join('・');
    if (m.phraseEntry(key) case final e? when e.zh.isNotEmpty) {
      return e.zh.join('・');
    }
    if (m.entry(key) case final e?) return e.zh.join('・');
    if (!AppSettings.shared.aiTranslate) return '字典未收錄，加入後可自行填寫意思';
    if (!m.translated.containsKey(key)) return 'AI 翻譯中…';
    final t = m.translated[key];
    return t == null ? '字典未收錄，加入後可自行填寫意思' : '$t（AI）';
  }

  Widget _row(Palette p, String key) {
    final e = m.entry(key);
    final pos = m.page[key]?.pos ?? (m.phrases.containsKey(key) ? '片語' : '');
    final row = SwipeRow(
      actions: [
        SwipeAction('刪除', SFIcons.trash, p.destructive, () => m.toggle(key)),
      ],
      child: RowTile(
        titleWidget: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    key,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(F.headline, w: w6, c: p.ink),
                  ),
                ),
                if (pos.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Text(
                    pos,
                    style: ts(F.cap, w: w6, c: p.accent),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 2),
            Text(
              _meaning(key),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ts(F.sub, c: p.sec),
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (e != null)
              Text(
                levelLabel(e.lv),
                style: ts(F.cap, w: w7, c: p.sec),
              ),
            if (m.saved(key)) ...[
              const SizedBox(width: 6),
              Icon(
                SFIcons.checkmarkCircleFill,
                size: 21,
                color: p.knowInk,
                semanticLabel: '已收藏',
              ),
            ],
          ],
        ),
      ),
    );
    if (m.issues[key] case final issue?) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row,
          ScanIssueActions(
            issue,
            onAccept: () => m.accept(key),
            onKeep: () => m.keep(key),
          ),
        ],
      );
    }
    return row;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: m,
    builder: (context, _) {
      final p = Palette.of(context);
      final unsure = m.unconfirmed;
      final sure = [
        for (final k in m.selected)
          if (!m.issues.containsKey(k)) k,
      ];
      return NavPage(
        title: '已選 ${m.selected.length} 個',
        actions: [
          if (m.selected.isNotEmpty)
            PillButton(
              label: '加入',
              height: 44,
              onTap: () => Navigator.of(context).pop(true),
            ),
        ],
        slivers: [
          if (unsure.isNotEmpty)
            Sec(
              header: '請確認（${unsure.length}）',
              footer: '可能是照片辨識錯誤，請對照課本。課本確實這樣寫，請選「保留」。',
              children: [
                for (final key in unsure)
                  KeyedSubtree(key: ValueKey(key), child: _row(p, key)),
              ],
            ),
          if (sure.isNotEmpty || unsure.isEmpty)
            Sec(
              footer: m.page.isEmpty ? null : '偵測到單字統整頁，詞性與中文意思將依頁面內容加入。',
              children: [
                if (m.selected.isEmpty)
                  RowTile(title: '尚未選取任何單字', titleColor: p.sec),
                for (final key in sure)
                  KeyedSubtree(key: ValueKey(key), child: _row(p, key)),
              ],
            ),
        ],
      );
    },
  );
}

/// 可疑的字下面那一塊：建議改成什麼，由使用者決定要改還是保留。掃描的清單和投稿頁共用
class ScanIssueActions extends StatelessWidget {
  const ScanIssueActions(
    this.issue, {
    super.key,
    required this.onAccept,
    required this.onKeep,
  });
  final ScanIssue issue;
  final VoidCallback onAccept, onKeep;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final to = issue.suggestion;
    Widget button(String label, VoidCallback onTap, {bool main = false}) =>
        IntrinsicWidth(
          child: PillButton(
            height: 44,
            semantic: label,
            onTap: onTap,
            fill: main ? p.accent : null,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ts(F.sub, w: w6, c: main ? p.onAccent : p.accent),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            issue.kind == ScanIssueKind.spelling ? '是不是「$to」？' : '詞性是不是 $to？',
            style: ts(F.sub, c: p.ink),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Flexible(child: button('改成 $to', onAccept, main: true)),
              const SizedBox(width: 10),
              button('保留', onKeep),
            ],
          ),
        ],
      ),
    );
  }
}

/// 只切掉上緣，左右和下面都不切
class _TopEdge extends CustomClipper<Rect> {
  const _TopEdge();
  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-2000, 0, size.width + 2000, size.height + 4000);
  @override
  bool shouldReclip(_TopEdge old) => false;
}

enum _Mark { none, match, picked }

/// 照片上的字框和手指畫的圈。線寬除以縮放倍率，放大時不會變粗
class _Marks extends CustomPainter {
  const _Marks({
    required this.words,
    required this.phrases,
    required this.phrase,
    required this.lasso,
    required this.zoom,
    required this.accent,
  });
  final List<(Rect, _Mark)> words;

  /// 片語的位置（跨行就好幾個）和有沒有選；沒選的畫底線，和課文書架一樣
  final List<(Rect, bool)> phrases;
  final Color phrase;
  final List<Offset> lasso;
  final double zoom;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    Paint line(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w / zoom
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final (r, on) in phrases) {
      if (on) {
        final box = RRect.fromRectAndRadius(
          r.inflate(2),
          Radius.circular(4 / zoom),
        );
        canvas
          ..drawRRect(box, Paint()..color = phrase.withValues(alpha: .35))
          ..drawRRect(box, line(phrase, 2));
      } else {
        final y = r.bottom + 2 / zoom;
        canvas.drawLine(Offset(r.left, y), Offset(r.right, y), line(phrase, 2));
      }
    }
    for (final (r, mark) in words) {
      if (mark == _Mark.none) continue;
      final box = RRect.fromRectAndRadius(
        r.inflate(1),
        Radius.circular(3 / zoom),
      );
      if (mark == _Mark.picked) {
        canvas
          ..drawRRect(box, Paint()..color = accent.withValues(alpha: .45))
          ..drawRRect(box, line(accent, 2));
        continue;
      }
      final dash = line(const Color(0xF2FF9500), 1.5)
        ..strokeCap = StrokeCap.butt;
      for (final m in (Path()..addRRect(box)).computeMetrics()) {
        for (var d = 0.0; d < m.length; d += 7 / zoom) {
          canvas.drawPath(m.extractPath(d, d + 4 / zoom), dash);
        }
      }
    }
    if (lasso.length > 1) {
      canvas
        ..drawPath(
          Path()..addPolygon(lasso, true),
          Paint()..color = accent.withValues(alpha: .12),
        )
        ..drawPath(Path()..addPolygon(lasso, false), line(accent, 3));
    }
  }

  @override
  bool shouldRepaint(_Marks old) => true;
}
