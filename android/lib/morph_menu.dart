// 選單從按鈕本身展開：收起時是一塊膠囊，打開時在同一個角往外長成選單。
// 動畫照 iOS 的 LiquidMorph：寬高展開帶一點回彈（約 0.42 秒）、內容淡入。

import 'dart:math' as math;
import 'dart:ui' as ui show lerpDouble;

import 'package:material_ui/material_ui.dart';

import 'ink.dart';
import 'squircle.dart';
import 'theme.dart';
import 'widgets.dart';
import 'sf_icons.dart';

/// 打開中的選單的收起函式。Android 返回鍵先收最上面那個（見 main.dart 的 _back）
final List<VoidCallback> openMorphMenus = [];

class MorphMenu extends StatefulWidget {
  const MorphMenu({
    super.key,
    required this.closedSize,
    required this.closed,
    required this.entries,
    this.anchor = Alignment.topRight,
    this.width = 260,
    this.maxHeight = 520,
    this.chrome = true,
  });

  /// 收起時是否由選單畫墨線外框＋陰影（預設）。closed 本身已經是 OwnBar 這類自帶外框的元件時要設 false，否則會疊兩層、邊框變粗
  final bool chrome;

  /// 收起時的大小
  final Size closedSize;

  /// 從哪個角往外長
  final Alignment anchor;

  /// 選單寬度與最大高度
  final double width, maxHeight;

  /// 收起時的內容（只放圖示或文字，膠囊由這裡畫）。open 為 null 代表在選單裡，不能再點
  final Widget Function(BuildContext context, VoidCallback? open) closed;
  final List<MenuEntry> Function() entries;

  @override
  State<MorphMenu> createState() => _MorphMenuState();
}

class _MorphMenuState extends State<MorphMenu>
    with SingleTickerProviderStateMixin {
  // iOS 的選單是 spring(duration 0.42, bounce 0.24)：約 0.42 秒，帶一點回彈
  late final AnimationController _ctl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  late final Animation<double> _grow = CurvedAnimation(
    parent: _ctl,
    curve: Curves.easeOutBack,
    reverseCurve: Curves.easeInCubic,
  );
  late final Animation<double> _fade = CurvedAnimation(
    parent: _ctl,
    curve: Curves.easeOut,
    reverseCurve: Curves.easeIn,
  );
  final _measure = GlobalKey();
  OverlayEntry? _entry;
  Rect _start = Rect.zero; // 收起時按鈕在覆蓋層裡的位置
  double _maxH = 520;
  double? _contentH; // 選單內容的自然高度（第一幀後量）

  @override
  void dispose() {
    openMorphMenus.remove(_close);
    _entry?.remove();
    _entry = null;
    _ctl.dispose();
    super.dispose();
  }

  void _open() {
    if (_entry != null) return;
    final overlay = Overlay.of(context, rootOverlay: true);
    final overlayBox = overlay.context.findRenderObject() as RenderBox;
    final box = context.findRenderObject() as RenderBox;
    _start = box.localToGlobal(Offset.zero, ancestor: overlayBox) & box.size;
    _maxH = math.min(
      widget.maxHeight,
      overlayBox.size.height - _start.top - 24,
    );
    _contentH = null;
    _entry = OverlayEntry(builder: _buildOverlay);
    overlay.insert(_entry!);
    openMorphMenus.add(_close);
    setState(() {});
    _ctl.forward(from: 0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final rb = _measure.currentContext?.findRenderObject() as RenderBox?;
      if (rb == null || _entry == null) return;
      _contentH = rb.size.height + 16; // 上下各 8 的內距
      _entry?.markNeedsBuild();
    });
  }

  void _close() {
    if (_entry == null) return;
    openMorphMenus.remove(_close);
    _ctl.reverse().then((_) {
      _entry?.remove();
      _entry = null;
      if (mounted) setState(() {});
    });
  }

  /// 面板在動畫某一刻的位置：寬高從按鈕長到選單，靠 anchor 那一側固定
  Rect _panel(double t) {
    final targetH = _contentH == null
        ? _start.height
        : math.min(_contentH!, _maxH);
    final w = ui.lerpDouble(_start.width, widget.width, t)!;
    final h = ui.lerpDouble(_start.height, targetH, t)!;
    final k = (widget.anchor.x + 1) / 2;
    final x = _start.left + (_start.width - w) * k;
    return Rect.fromLTWH(x, _start.top, w, h);
  }

  List<Widget> _rows(Palette p) => [
    for (final e in widget.entries())
      if (e.header)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text(
            e.title,
            style: ts(F.cap, w: w6, c: p.ter),
          ),
        )
      else
        Tap(
          label: e.title,
          onTap: () {
            e.onTap?.call();
            if (e.keepOpen) {
              _entry?.markNeedsBuild();
            } else {
              _close();
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                SizedBox(
                  width: 24,
                  child: e.checked
                      ? Icon(SFIcons.checkmark, size: 18, color: p.ink)
                      : null,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        e.title,
                        style: ts(
                          F.body,
                          c: e.destructive ? p.destructive : p.ink,
                        ),
                      ),
                      if (e.subtitle != null)
                        Text(
                          e.subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ts(F.cap, c: p.sec),
                        ),
                    ],
                  ),
                ),
                if (e.icon != null)
                  Icon(
                    e.icon,
                    size: 19,
                    color: e.destructive ? p.destructive : p.ink,
                  ),
              ],
            ),
          ),
        ),
  ];

  Widget _buildOverlay(BuildContext ctx) {
    final p = Palette.of(ctx);
    final w0 = widget.closedSize.width;
    final h0 = widget.closedSize.height;
    final k = (widget.anchor.x + 1) / 2;
    return AnimatedBuilder(
      animation: _ctl,
      builder: (ctx, _) {
        final g = _grow.value;
        final f = _fade.value;
        final r = _panel(g);
        final radius = ui.lerpDouble(math.min(w0, h0) / 2, 30, g)!;
        // 覆蓋層沒有 Material 祖先，文字會變成黃色雙底線；這裡包一層透明的 Material
        return Material(
          type: MaterialType.transparency,
          child: Stack(
            children: [
              // 選單外的地方點一下就收起
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _close,
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned.fromRect(
                rect: r,
                child: DecoratedBox(
                  decoration: inkDecoration(p, fill: p.card, radius: radius),
                  child: ClipPath(
                    clipper: ShapeBorderClipper(
                      shape: SquircleBorder(radius: radius),
                    ),
                    child: Stack(
                      clipBehavior: Clip.hardEdge,
                      children: [
                        // 收起的內容：淡出
                        Positioned(
                          left: (r.width - w0) * k,
                          top: 0,
                          width: w0,
                          height: h0,
                          child: IgnorePointer(
                            child: Opacity(
                              opacity: (1 - f).clamp(0.0, 1.0),
                              child: widget.closed(ctx, null),
                            ),
                          ),
                        ),
                        // 選單項目：淡入
                        Positioned(
                          left: (r.width - widget.width) * k,
                          top: 0,
                          width: widget.width,
                          height: r.height,
                          child: IgnorePointer(
                            ignoring: f < 1,
                            child: Opacity(
                              opacity: f.clamp(0.0, 1.0),
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                child: SizedBox(
                                  width: widget.width,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    mainAxisSize: MainAxisSize.min,
                                    children: _rows(p),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // 量內容高度用，畫面上看不到
              Positioned(
                left: 0,
                top: 0,
                width: widget.width,
                child: Offstage(
                  child: Column(
                    key: _measure,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: _rows(p),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final w0 = widget.closedSize.width;
    final h0 = widget.closedSize.height;
    return SizedBox(
      width: w0,
      height: h0,
      child: Opacity(
        opacity: _entry == null ? 1 : 0,
        child: IgnorePointer(
          ignoring: _entry != null,
          child: widget.chrome
              ? DecoratedBox(
                  decoration: inkDecoration(
                    p,
                    fill: p.card,
                    radius: math.min(w0, h0) / 2,
                  ),
                  child: widget.closed(context, _open),
                )
              : widget.closed(context, _open),
        ),
      ),
    );
  }
}
