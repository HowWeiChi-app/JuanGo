// 新手導覽：介紹主推功能。介紹到的那一塊真的浮起來、其他變暗（和長按選單同一種效果），旁邊放一張說明卡。
// 初始設定完成後第一次進主頁跑一次；設定 › 說明 可以重看。步驟和文字要和 iOS 的 Tour.swift 一致。

import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ink.dart';
import 'theme.dart';
import 'widgets.dart';

class TourStep {
  const TourStep(this.id, this.tab, this.title, this.text);
  final String id, title, text;
  final int tab;
}

class Tour {
  Tour._();

  static const steps = [
    TourStep('today', 0, '今日學習', '每天從這裡開始。捲字依間隔複習安排單字，在快忘記時再次出現，從「初見」練到「精通」。'),
    TourStep('battle', 0, '單字對戰', '和積分相近的玩家即時對戰，一局 10 題，答對越快分數越高。也能用房間代碼邀請朋友。'),
    TourStep(
      'exams',
      0,
      '考古題',
      '111 到 115 年的學測、統測和會考英文選擇題，可以整份作答或依題型練習，答錯的單字能一次加入複習。',
    ),
    TourStep('explore', 1, '探索新單字', '左右滑動認識新單字，附發音、例句和相似字詞，想學的就點「加入我的單字」。'),
    TourStep('ways', 2, '拍照加入單字', '拍下課本的單字表，選好就能一次加入。也可以匯入檔案或貼上清單。'),
    TourStep(
      'shelf',
      2,
      '課本專區',
      '拍下課文，變成點任何一個字都能查意思的電子書；也能直接加入課本每一課的單字。免費版各可試用 1 課。',
    ),
    TourStep(
      'ai',
      4,
      'AI 功能',
      'AI 會翻譯字典沒有的單字，開通 Pro 還會幫單字寫例句。點「看 AI 功能」就能查看和開關。想再看一次導覽，請至設定的「說明」。',
    ),
  ];

  /// 浮起來的那一塊
  static final lit = ValueNotifier<String?>(null);
  static final _spots = <String, BuildContext>{};

  /// 主畫面登記：換到某個分頁的第一層
  static void Function(int tab)? showTab;

  /// 分頁列的圖示和名稱，順序和 MainTabs 一樣
  static const tabs = [
    ('tab_home', '主頁'),
    ('tab_cards', '探索'),
    ('tab_add', '新增'),
    ('tab_book', '字庫'),
    ('tab_person', '我的'),
  ];

  /// 主畫面登記：分頁列上的那一顆，介紹時一起亮起，使用者才知道在哪一頁
  static BuildContext? Function(int tab)? tabButton;

  /// 主畫面登記：打開設定裡的「AI 功能」
  static VoidCallback? openAI;

  /// 主畫面登記：某個分頁的畫面，用來找它的捲動位置
  static BuildContext? Function(int tab)? page;

  static ScrollPosition? _scroll(int tab) {
    ScrollPosition? found;
    void visit(Element e) {
      if (found != null) return;
      if (e is StatefulElement && e.state is ScrollableState) {
        final pos = (e.state as ScrollableState).position;
        if (pos.axis == Axis.vertical && pos.hasContentDimensions) found = pos;
      }
      if (found == null) e.visitChildElements(visit);
    }

    final c = page?.call(tab);
    if (c != null && c.mounted) c.visitChildElements(visit);
    return found;
  }

  static void _toTop(int tab) {
    final pos = _scroll(tab);
    if (pos != null && pos.pixels != 0) pos.jumpTo(0);
  }

  /// 再點一次目前的分頁：捲回最上方（照 iOS）
  static void scrollToTop(int tab) {
    final pos = _scroll(tab);
    if (pos == null || pos.pixels <= 0) return;
    pos.animateTo(
      0,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
    );
  }

  /// 初始設定剛完成：只自動跑一次
  static Future<void> startOnce(BuildContext? Function() context) async {
    final p = await SharedPreferences.getInstance();
    if (p.getBool('tourSeen') ?? false) return;
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    final c = context();
    if (c != null && c.mounted) await start(c);
  }

  static Future<void> start(BuildContext context) async {
    unawaited(
      SharedPreferences.getInstance().then((p) => p.setBool('tourSeen', true)),
    );
    await showGeneralDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 250),
      transitionBuilder: (_, a, _, child) =>
          FadeTransition(opacity: a, child: child),
      pageBuilder: (_, _, _) => const TourOverlay(),
    );
    lit.value = null;
  }
}

/// 新手導覽會介紹到的地方，id 對應 [Tour.steps]
class TourSpot extends StatefulWidget {
  const TourSpot(this.id, {super.key, required this.child});
  final String id;
  final Widget child;
  @override
  State<TourSpot> createState() => _TourSpotState();
}

class _TourSpotState extends State<TourSpot> {
  @override
  void initState() {
    super.initState();
    Tour._spots[widget.id] = context;
  }

  @override
  void dispose() {
    if (Tour._spots[widget.id] == context) Tour._spots.remove(widget.id);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: Tour.lit,
    child: widget.child,
    builder: (c, id, child) => AnimatedScale(
      scale: id == widget.id && !MediaQuery.disableAnimationsOf(c) ? 1.03 : 1,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      child: child,
    ),
  );
}

class TourOverlay extends StatefulWidget {
  const TourOverlay({super.key});
  @override
  State<TourOverlay> createState() => _TourOverlayState();
}

class _TourOverlayState extends State<TourOverlay> {
  int _i = 0;

  /// 亮起的那一塊；換頁、還在找位置時是 null
  Rect? _spot;

  /// 分頁列上目前這一頁的那一顆
  Rect? _tab;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _go(0));
  }

  Future<void> _go(int i) async {
    if (!mounted) return;
    if (i >= Tour.steps.length) return _end();
    final step = Tour.steps[i];
    if (i == 0 || Tour.steps[_i].tab != step.tab) {
      Tour._toTop(Tour.steps[_i].tab); // 為了介紹而捲動過的頁面，離開時捲回頂端
    }
    setState(() {
      _i = i;
      _spot = null;
    });
    Tour.lit.value = null;
    Tour.showTab?.call(step.tab);
    // 分頁先亮起來，再亮內容
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _tab = _tabRect(step.tab));
    });
    Rect? last;
    // 最多等 2.5 秒：分頁第一次打開要時間排版
    for (var n = 0; n < 25; n++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (!mounted || _i != i) return;
      final r = _find(step.id);
      if (r == null && !Tour._spots.containsKey(step.id)) {
        // 還在畫面下方、沒有排版：往下捲一段再找
        final pos = Tour._scroll(step.tab);
        if (n > 2 && pos != null && pos.pixels < pos.maxScrollExtent) {
          pos.jumpTo(
            min(pos.pixels + pos.viewportDimension * .7, pos.maxScrollExtent),
          );
        }
      }
      if (r != null && r == last) {
        // 位置不再變動才亮起
        setState(() {
          _spot = r;
          _tab = _tabRect(step.tab);
        });
        Tour.lit.value = step.id;
        return;
      }
      last = r;
    }
    unawaited(_go(i + 1)); // 找不到就跳過這一步
  }

  Rect? _tabRect(int tab) {
    final box = Tour.tabButton?.call(tab)?.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return null;
    return (box.localToGlobal(Offset.zero) & box.size).inflate(4);
  }

  Rect? _find(String id) {
    final c = Tour._spots[id];
    if (c == null || !c.mounted) return null;
    final box = c.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return null;
    Rect rect() => box.localToGlobal(Offset.zero) & box.size;
    // 被捲到看不見的地方就捲回來
    final scroll = Scrollable.maybeOf(c);
    final view = scroll?.context.findRenderObject();
    if (scroll != null && view is RenderBox && view.hasSize) {
      final area = view.localToGlobal(Offset.zero) & view.size;
      final top = area.top + MediaQuery.paddingOf(context).top + 58;
      final r = rect(), pos = scroll.position;
      if (pos.axis == Axis.vertical &&
          (r.top < area.top + 1 || r.bottom > area.bottom)) {
        final to = (pos.pixels + r.top - top).clamp(
          pos.minScrollExtent,
          pos.maxScrollExtent,
        );
        // 已經捲到位、卡片還是比畫面高：亮起看得到的部分
        if ((to - pos.pixels).abs() < 1) return r.intersect(area);
        pos.jumpTo(to);
        return null; // 下一輪再量
      }
    }
    return rect();
  }

  void _end() {
    Tour.lit.value = null;
    Tour._toTop(Tour.steps[_i].tab);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final hole = _spot?.inflate(10);
    final still = MediaQuery.disableAnimationsOf(context);
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 整個畫面變暗，留一個圓角的洞；導覽時底下不能點
          TweenAnimationBuilder<double>(
            key: ValueKey(hole),
            tween: Tween(begin: hole == null || still ? 1 : 0, end: 1),
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeOutCubic,
            builder: (_, t, _) => CustomPaint(
              painter: _Shade(hole?.inflate(-10 * (1 - t)), _tab),
            ),
          ),
          if (hole != null)
            CustomSingleChildLayout(
              delegate: _Beside(hole, MediaQuery.paddingOf(context), _tab),
              child: TweenAnimationBuilder<double>(
                key: ValueKey(_i),
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 200),
                builder: (_, t, child) => Opacity(opacity: t, child: child),
                child: _card(context),
              ),
            ),
        ],
      ),
    );
  }

  Widget _card(BuildContext context) {
    final p = Palette.of(context);
    final s = Tour.steps[_i];
    final last = _i == Tour.steps.length - 1;
    final (icon, name) = Tour.tabs[s.tab];
    final next = last ? null : Tour.steps[_i + 1].tab;
    final moves = next != null && next != s.tab;
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: inkDecoration(p, radius: Radii.section),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SymbolIcon(icon, size: 18, color: p.accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '「$name」分頁',
                    style: ts(F.foot, w: w6, c: p.accent),
                  ),
                ),
                Text(
                  '${_i + 1} / ${Tour.steps.length}',
                  style: ts(F.cap, c: p.sec),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              s.title,
              style: ts(F.headline, w: w6, c: p.ink),
            ),
            const SizedBox(height: 6),
            Text(s.text, style: ts(F.sub, c: p.sec, h: 1.35)),
            const SizedBox(height: 10),
            Row(
              children: [
                Tap(
                  label: last ? '完成' : '略過',
                  onTap: _end,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(0, 10, 20, 10),
                    child: Text(
                      last ? '完成' : '略過',
                      style: ts(F.sub, w: w6, c: p.accent),
                    ),
                  ),
                ),
                const Spacer(),
                PrimaryButton(
                  // 下一步在別的分頁：先說要去哪一頁
                  label: last
                      ? '看 AI 功能'
                      : moves
                      ? '前往「${Tour.tabs[next].$2}」'
                      : '下一步',
                  height: 38,
                  width: last || moves ? 136 : 96,
                  onTap: () {
                    if (!last) return unawaited(_go(_i + 1));
                    _end();
                    Tour.openAI?.call();
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Shade extends CustomPainter {
  const _Shade(this.hole, this.tab);
  final Rect? hole, tab;
  @override
  void paint(Canvas canvas, Size size) {
    var path = Path()..addRect(Offset.zero & size);
    for (final h in [?hole, ?tab]) {
      if (h.isEmpty) continue;
      final cut = Path()
        ..addRRect(
          RRect.fromRectAndRadius(
            h,
            Radius.circular(min(Radii.section + 10, h.height / 2)),
          ),
        );
      path = Path.combine(PathOperation.difference, path, cut);
    }
    canvas.drawPath(path, Paint()..color = Colors.black.withValues(alpha: .6));
  }

  @override
  bool shouldRepaint(_Shade old) => old.hole != hole || old.tab != tab;
}

/// 說明卡：下面放得下就放下面，不然放上面；兩邊都放不下就疊在那一塊裡面
class _Beside extends SingleChildLayoutDelegate {
  const _Beside(this.hole, this.safe, this.tab);
  final Rect hole;

  /// 亮起的分頁圖示：在畫面底部時，說明卡不能蓋住它
  final Rect? tab;
  final EdgeInsets safe;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => BoxConstraints(
    maxWidth: min(380, c.maxWidth - 36),
    maxHeight: c.maxHeight - safe.vertical,
  );

  @override
  Offset getPositionForChild(Size size, Size child) {
    var bottom = size.height - max(safe.bottom, 12) - 8;
    if (tab case final t? when t.top > size.height * .75) {
      bottom = min(bottom, t.top - 8);
    }
    final y = hole.bottom + 14 + child.height <= bottom
        ? hole.bottom + 14
        : hole.top - 14 - child.height >= safe.top + 4
        ? hole.top - 14 - child.height
        // 大卡片（探索）：放在卡片裡面，留出底下那排按鈕
        : max(safe.top + 4, min(bottom, hole.bottom - 104) - child.height);
    return Offset((size.width - child.width) / 2, y);
  }

  @override
  bool shouldRelayout(_Beside old) =>
      old.hole != hole || old.safe != safe || old.tab != tab;
}
