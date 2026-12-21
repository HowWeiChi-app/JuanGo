// 圈選單字頁（照 iOS 的 ScanView）：深色頁面，照片裝在圓角外框的卡片裡，
// 照片上符合篩選條件的字畫橘色虛線框，點一下選取（選取後是主題色填滿）。
// 底部是找字條件（輸入框＋篩選與範例膠囊）、狀態列、「選取黃框／看清單」。
// 按「加入」照 iOS 直接加入（先過 addWithinQuota 配額），加完回報數量，不再經過候選字面板。

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'ink.dart';
import 'models.dart';
import 'settings.dart';
import 'sf_icons.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';
import 'word_quota.dart';
import 'word_scan.dart';

class ScanWordsPage extends StatefulWidget {
  const ScanWordsPage({
    super.key,
    required this.path,
    required this.photo,
    required this.words,
    this.destination,
    this.onDone,
  });
  final String path;
  final ui.Size photo;
  final List<ScanWord> words;

  /// 存到哪個清單（nil 是我的單字），跟 iOS ScanView 一樣
  final WordList? destination;

  /// 加入後回報加了幾個字（呼叫端跳「已加入 N 個單字」）
  final ValueChanged<int>? onDone;

  @override
  State<ScanWordsPage> createState() => _ScanWordsPageState();
}

/// iOS 的 examples：點了就當成指令執行
const _examples = ['第4級以上', '只要動詞', '難的字', '包含已加入', '全部選取', '清除'];

/// 詞性對應：指令用的中英文字 → 字典的詞性縮寫，以及顯示名稱
const _posWords = [
  ('名詞', 'n.'),
  ('noun', 'n.'),
  ('動詞', 'v.'),
  ('verb', 'v.'),
  ('形容詞', 'adj.'),
  ('adjective', 'adj.'),
  ('副詞', 'adv.'),
  ('adverb', 'adv.'),
];
const _posNames = {'n.': '名詞', 'v.': '動詞', 'adj.': '形容詞', 'adv.': '副詞'};

class _ScanWordsPageState extends State<ScanWordsPage> {
  final _selected = <String>{};
  final _instr = TextEditingController();
  final _focus = FocusNode();

  // 篩選條件（照 iOS 的 ScanFilter）；預設從 2 級起，和 iOS 一樣
  late int _min = math.max(2, int.tryParse(AppSettings.shared.level) ?? 2);
  int _max = 6;
  Set<String> _pos = {};
  bool _onlyNew = true;

  // 指令執行後的提示（例如「無法理解此指令」），顯示在狀態列
  String? _flash;

  @override
  void dispose() {
    _instr.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool _saved(DictEntry e) => AppStore.shared.word(e.w)?.inMyWords ?? false;

  /// 照 iOS ScanFilter.accepts：字典有的字、等級在範圍內、詞性對得上（用字典的詞性近似照片裡的用法）、未加入的才留
  bool _accepts(ScanWord w) {
    final e = w.entry;
    if (e == null) return false;
    final lv = int.tryParse(e.lv);
    if (lv == null || lv < _min || lv > _max) return false;
    if (_pos.isNotEmpty && !_pos.any(e.pos.contains)) return false;
    if (_onlyNew && _saved(e)) return false;
    return true;
  }

  Set<String> get _matches => {
    for (final w in widget.words)
      if (_accepts(w)) w.key,
  };

  String get _summary {
    final parts = [_min == _max ? '第$_min級' : '第$_min–$_max級'];
    if (_pos.isNotEmpty) {
      parts.add(
        _posNames.entries
            .where((e) => _pos.contains(e.key))
            .map((e) => e.value)
            .join('/'),
      );
    }
    if (_onlyNew) parts.add('未加入');
    return parts.join('・');
  }

  void _toggle(String key) => setState(() {
    _flash = null;
    _selected.contains(key) ? _selected.remove(key) : _selected.add(key);
  });

  /// 選到的字（字典沒有的字用空白意思），照 iOS tryAdd：先過配額，再加入
  void _add() {
    final byKey = {for (final w in widget.words) w.key: w};
    final entries = [
      for (final k in _selected) byKey[k]?.entry ?? DictEntry.custom(k, ''),
    ];
    addWithinQuota(
      context,
      entries,
      () => _commit(entries),
      toList: widget.destination != null,
    );
  }

  void _commit(List<DictEntry> entries) {
    var n = 0;
    for (final e in entries) {
      if (AppStore.shared.add(e, list: widget.destination) != null) n += 1;
    }
    // 先關頁面再通知，提示才不會被一起關掉
    Navigator.of(context).pop();
    widget.onDone?.call(n);
  }

  /// 照 iOS InstructionParser 的主要規則：清除、等級（第N級／以上／以下／到）、難易、詞性、已加入、全部選取。
  /// 回傳提示文字；nil（null）代表看不懂。
  String? _apply(String raw) {
    final s = raw.toLowerCase().replaceAll(' ', '');
    if (['清除', '全不選', '取消全部', '取消選取', 'clear', 'none'].any(s.contains)) {
      _selected.clear();
      return '已清除選取';
    }
    var understood = false;
    const digits = {
      '1': 1,
      '2': 2,
      '3': 3,
      '4': 4,
      '5': 5,
      '6': 6,
      '一': 1,
      '二': 2,
      '兩': 2,
      '三': 3,
      '四': 4,
      '五': 5,
      '六': 6,
    };
    final chars = s.split('');
    final nums = <(int, int)>[];
    for (var i = 0; i < chars.length; i++) {
      final n = digits[chars[i]];
      if (n != null) nums.add((n, i));
    }
    if (s.contains('級') || s.contains('lv') || s.contains('level')) {
      if (nums.length >= 2) {
        _min = math.min(nums[0].$1, nums[1].$1);
        _max = math.max(nums[0].$1, nums[1].$1);
        understood = true;
      } else if (nums.isNotEmpty) {
        final n = nums.first.$1;
        final tail = chars
            .sublist(math.min(chars.length, nums.first.$2 + 1))
            .join();
        if (tail.contains('以上') || tail.contains('+') || tail.contains('up')) {
          _min = n;
          _max = 6;
        } else if (tail.contains('以下') || tail.contains('以內')) {
          _min = 1;
          _max = n;
        } else {
          _min = n;
          _max = n;
        }
        understood = true;
      }
    }
    if (['難', '進階', '高級', 'hard', 'difficult'].any(s.contains)) {
      _min = 5;
      _max = 6;
      understood = true;
    }
    if (['簡單', '基礎', '國中', 'easy', 'basic'].any(s.contains)) {
      _min = 1;
      _max = 2;
      understood = true;
    }
    if (['所有等級', '不限等級', '全部等級'].any(s.contains)) {
      _min = 1;
      _max = 6;
      understood = true;
    }
    final pos = {
      for (final (word, code) in _posWords)
        if (s.contains(word) && !(word == '名詞' && s.contains('代名詞'))) code,
    };
    if (pos.isNotEmpty) {
      _pos = pos;
      understood = true;
    }
    if (['所有詞性', '不限詞性'].any(s.contains)) {
      _pos = {};
      understood = true;
    }
    if (['包含已加入', '包括已加入', '含已加入', '已經加入的也', '不管有沒有加入'].any(s.contains)) {
      _onlyNew = false;
      understood = true;
    } else if ([
      '沒學過',
      '還沒加入',
      '未加入',
      '沒加入',
      '新的',
      '不會',
      '生字',
      'new',
    ].any(s.contains)) {
      _onlyNew = true;
      understood = true;
    }
    if (['全部', '全選', '都選', '所有', 'all'].any(s.contains)) {
      // 「全部選取」：選取目前符合條件的字（和 iOS 的 selectAll 一樣）
      _selected
        ..clear()
        ..addAll(_matches);
      return '已選取 ${_matches.length} 個字';
    }
    if (!understood) return null;
    // 其他條件：照 iOS 的 selectMatches，選取符合的字
    _selected
      ..clear()
      ..addAll(_matches);
    return _selected.isEmpty
        ? '沒有符合「$_summary」的單字'
        : '找到 ${_selected.length} 個：$_summary';
  }

  void _run([String? text]) {
    final raw = (text ?? _instr.text).trim();
    if (raw.isEmpty) return;
    _focus.unfocus();
    setState(() {
      final msg = _apply(raw);
      if (msg != null) _instr.clear();
      _flash = msg ?? '無法理解此指令，請換一種說法';
    });
  }

  void _showFilterMenu(BuildContext context) {
    void update(VoidCallback change) => setState(() {
      change();
      _flash = null;
    });
    showAppMenu(context, [
      for (var n = 1; n <= 6; n++)
        MenuEntry(
          '第$n級以上',
          checked: _min == n && _max == 6,
          onTap: () => update(() {
            _min = n;
            _max = 6;
          }),
        ),
      for (final e in _posNames.entries)
        MenuEntry(
          e.value,
          checked: _pos.contains(e.key),
          keepOpen: true,
          onTap: () => update(() {
            if (_pos.contains(e.key)) {
              _pos.remove(e.key);
            } else {
              _pos.add(e.key);
            }
          }),
        ),
      MenuEntry(
        '僅尋找尚未加入的單字',
        checked: _onlyNew,
        keepOpen: true,
        onTap: () => update(() => _onlyNew = !_onlyNew),
      ),
    ]);
  }

  /// 照片上的字框：選取的字填主題色；符合條件但還沒選的字是橘色虛線框
  Widget _box(
    ScanWord word,
    double w,
    double h,
    Palette p,
    Set<String> matches,
  ) {
    final r = word.box;
    final on = _selected.contains(word.key);
    final candidate = matches.contains(word.key);
    if (!on && !candidate) return const SizedBox.shrink();
    final sx = w / widget.photo.width;
    final sy = h / widget.photo.height;
    return Positioned(
      left: r.left * sx,
      top: r.top * sy,
      width: r.width * sx,
      height: r.height * sy,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _toggle(word.key),
        child: on
            ? DecoratedBox(
                decoration: BoxDecoration(
                  color: p.accent.withAlpha(115),
                  border: Border.all(color: p.accent, width: 2),
                  borderRadius: BorderRadius.circular(3),
                ),
              )
            : CustomPaint(painter: _DashedBoxPainter()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Theme(
    // 照 iOS 的 .environment(\.colorScheme, .dark)：這一頁用深色調色盤
    data: buildTheme(Brightness.dark),
    child: Builder(
      builder: (context) {
        final p = Palette.of(context);
        final matches = _matches;
        final picked = _selected.length;
        return NavPage(
          title: '圈選單字',
          leading: BarIcon(
            icon: SFIcons.xmark,
            label: '關閉',
            onTap: () => Navigator.of(context).pop(),
          ),
          // iOS：選了字才出現右上角「加入 N 個」膠囊
          actions: [
            if (picked > 0)
              BarIcon(
                icon: SFIcons.checkmark,
                label: '加入 $picked 個',
                color: p.accent,
                onTap: _add,
              ),
          ],
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: LayoutBuilder(
                  builder: (c, cons) {
                    final w = cons.maxWidth;
                    final h = w * widget.photo.height / widget.photo.width;
                    return DecoratedBox(
                      decoration: inkDecoration(p, fill: p.card, radius: 26),
                      child: Padding(
                        padding: const EdgeInsets.all(inkLine),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: InteractiveViewer(
                            maxScale: 4,
                            child: SizedBox(
                              width: w - inkLine * 2,
                              height: h - inkLine * 2,
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    child: Image.file(
                                      File(widget.path),
                                      fit: BoxFit.fill,
                                    ),
                                  ),
                                  // iOS：每個辨識到的字都能點選（只有符合條件的字才畫橘框）
                                  for (final word in widget.words)
                                    _box(
                                      word,
                                      w - inkLine * 2,
                                      h - inkLine * 2,
                                      p,
                                      matches,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
          bottom: _panel(context, p, matches),
        );
      },
    ),
  );

  Widget _panel(BuildContext context, Palette p, Set<String> matches) {
    final picked = _selected.length;
    final sub =
        _flash ??
        (picked == 0
            ? '黃色虛線框：符合「$_summary」的 ${matches.length} 個字'
            : _selected.take(6).join(', ') + (picked > 6 ? '…' : ''));
    final canPick = picked > 0 || matches.isNotEmpty;
    return Container(
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
      decoration: inkDecoration(p, fill: p.card, radius: Radii.section),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 找字條件：魔法棒＋輸入框，有字時出現「執行」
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
                      hintStyle: ts(F.body, c: p.sec),
                    ),
                  ),
                ),
                if (_instr.text.trim().isNotEmpty)
                  Tap(
                    label: '執行',
                    onTap: () => _run(),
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
          // 篩選膠囊（點了打開條件選單）和範例膠囊
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Tap(
                  label: '篩選',
                  onTap: () => _showFilterMenu(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: p.accent.withAlpha(64),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          SFIcons.lineHorizontal3DecreaseCircleFill,
                          size: 15,
                          color: p.ink,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _summary,
                          style: ts(F.foot, w: w6, c: p.ink),
                        ),
                      ],
                    ),
                  ),
                ),
                for (final ex in _examples) ...[
                  const SizedBox(width: 8),
                  Tap(
                    label: ex,
                    onTap: () => _run(ex),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: p.ink.withAlpha(23),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        ex,
                        style: ts(F.foot, w: w6, c: p.ink),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          // 狀態列：左邊是選取狀態，右邊是「選取黃框」（已選時變「看清單」）
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      picked == 0 ? '點按單字或畫圈選取' : '已選 $picked 個',
                      style: ts(F.headline, w: w6, c: p.ink),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      sub,
                      style: ts(F.foot, c: p.sec),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Tap(
                label: picked == 0 ? '選取黃框' : '看清單',
                onTap: canPick
                    ? () {
                        if (picked == 0) {
                          setState(() {
                            _selected
                              ..clear()
                              ..addAll(matches);
                            _flash = '已選取 ${matches.length} 個字';
                          });
                        } else {
                          _add();
                        }
                      }
                    : null,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  decoration: ShapeDecoration(
                    color: canPick ? p.accent : p.sec.withAlpha(90),
                    shape: const StadiumBorder(),
                  ),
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

/// 橘色虛線框（照 iOS 的 dash [4, 3]，線寬 1.5）
class _DashedBoxPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xF2FF9500)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final rect = Rect.fromLTWH(0.75, 0.75, size.width - 1.5, size.height - 1.5);
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(3)));
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(
          metric.extractPath(d, math.min(d + 4, metric.length)),
          paint,
        );
        d += 7;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
