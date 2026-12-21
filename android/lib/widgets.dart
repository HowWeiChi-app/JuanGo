// 共用元件。Android 沒有 iOS 的清單、選單與導覽列，這裡做出相同排版的版本，
// 各畫面就能用和 SwiftUI 差不多的結構來寫。

import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'services.dart';
import 'settings.dart';
import 'store.dart';
import 'ink.dart';
import 'theme.dart';
import 'squircle.dart';

/// 單字資料或設定改變時都要重畫的畫面用這個
Listenable get appData =>
    Listenable.merge([AppStore.shared, AppSettings.shared]);

/// 頁面底部要留多少空間（分頁裡要避開浮動的分頁列）
class BottomInset extends InheritedWidget {
  const BottomInset({super.key, required this.value, required super.child});
  final double value;
  static double of(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<BottomInset>()?.value ??
      (24 + MediaQuery.paddingOf(c).bottom);
  @override
  bool updateShouldNotify(BottomInset old) => old.value != value;
}

/// 平板、折疊機展開和橫向時，內容最寬 640，置中並用底色補滿兩側（也避開橫向的鏡頭缺口）
class Readable extends StatelessWidget {
  const Readable({super.key, required this.child});
  static const maxWidth = 640.0;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final media = MediaQuery.of(context);
      final center = max(0.0, (c.maxWidth - maxWidth) / 2);
      final left = max(center, media.padding.left);
      final right = max(center, media.padding.right);
      return PaperBackground(
        child: Padding(
          padding: EdgeInsets.only(left: left, right: right),
          // 不裁切：滑進滑出的卡片和頁面不會在欄寬的硬邊上被切掉
          child: MediaQuery(
            data: media.copyWith(
              size: Size(c.maxWidth - left - right, media.size.height),
              padding: media.padding.copyWith(left: 0, right: 0),
              viewPadding: media.viewPadding.copyWith(left: 0, right: 0),
            ),
            child: child,
          ),
        ),
      );
    },
  );
}

// MARK: 按鈕

/// 按下會變淡的可點元件；onTap 為 null 時顯示成停用
class Tap extends StatefulWidget {
  const Tap({
    super.key,
    required this.child,
    this.onTap,
    this.onDoubleTap,
    this.onLongPress,
    this.dim = true,
    this.label,
  });
  final Widget child;
  final VoidCallback? onTap, onDoubleTap, onLongPress;
  final bool dim;
  final String? label;
  @override
  State<Tap> createState() => _TapState();
}

class _TapState extends State<Tap> {
  bool _down = false;
  void _set(bool v) {
    if (mounted && v != _down) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => _set(true) : null,
        onTapUp: enabled ? (_) => _set(false) : null,
        onTapCancel: enabled ? () => _set(false) : null,
        onTap: widget.onTap,
        onDoubleTap: widget.onDoubleTap,
        onLongPress: widget.onLongPress,
        child: AnimatedOpacity(
          duration: Duration(milliseconds: _down ? 40 : 160),
          opacity: !enabled && widget.dim ? .4 : (_down ? .55 : 1),
          child: widget.child,
        ),
      ),
    );
  }
}

/// iOS 版的膠囊按鈕：有 fill 是主要動作，沒有是次要動作；高度超過 56 變成圓角方塊
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    this.label,
    this.icon,
    this.child,
    this.fill,
    this.fg,
    this.height = 50,
    this.width,
    this.onTap,
    this.semantic,
  });
  final String? label, semantic;
  final IconData? icon;
  final Widget? child;
  final Color? fill, fg;
  final double height;
  final double? width;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final color = fg ?? p.ink;
    final content =
        child ??
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) Icon(icon, size: 19, color: color),
            if (icon != null && label != null) const SizedBox(width: 6),
            if (label != null)
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label!,
                    maxLines: 1,
                    style: ts(F.headline, w: w6, c: color),
                  ),
                ),
              ),
          ],
        );
    return InkPress(
      onTap: onTap,
      label: semantic ?? label,
      fill: fill ?? p.card,
      radius: height > 56 ? Radii.section : height / 2,
      child: Container(
        height: height,
        width: width,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: color),
          child: IconTheme.merge(
            data: IconThemeData(color: color),
            child: content,
          ),
        ),
      ),
    );
  }
}

/// 純文字的連結按鈕（取代 Material 的 TextButton）：按下會變淡，跟其他按鈕的手感一樣
class TextBtn extends StatelessWidget {
  const TextBtn({super.key, required this.label, this.onTap, this.style});
  final String label;
  final VoidCallback? onTap;
  final TextStyle? style;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Tap(
      label: label,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Text(label, style: style ?? ts(F.sub, c: p.accent)),
      ),
    );
  }
}

/// 主要動作的膠囊按鈕（主題色）
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.height = 50,
    this.width,
  });
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final double height;
  final double? width;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return PillButton(
      label: label,
      icon: icon,
      fill: p.accent,
      fg: p.onAccent,
      height: height,
      width: width,
      onTap: onTap,
    );
  }
}

/// 可選的方塊（目標、字體、題型）
class ChoiceTile extends StatelessWidget {
  const ChoiceTile({
    super.key,
    required this.selected,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
  });
  final bool selected;
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final fg = selected ? p.onAccent : p.ink;
    return InkPress(
      onTap: onTap,
      fill: selected ? p.accent : p.card,
      radius: Radii.lg,
      padding: padding,
      child: DefaultTextStyle.merge(
        style: TextStyle(color: fg),
        child: IconTheme.merge(
          data: IconThemeData(color: fg),
          child: child,
        ),
      ),
    );
  }
}

/// 圓形圖示按鈕（關閉、返回、更多）
class CircleBtn extends StatelessWidget {
  const CircleBtn({
    super.key,
    required this.icon,
    this.onTap,
    this.label,
    this.size = 36,
    this.color,
    this.fill,
    this.radius,
  });
  final IconData icon;
  final VoidCallback? onTap;
  final String? label;
  final double size;
  final Color? color;
  // 預設是圓形；給 radius 可以變圓角方塊，fill 指定底色
  final Color? fill;
  final double? radius;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return InkPress(
      onTap: onTap,
      label: label,
      fill: fill,
      radius: radius ?? size / 2,
      child: SizedBox(
        width: size,
        height: size,
        child: Icon(icon, size: size * .52, color: color ?? p.ink),
      ),
    );
  }
}

/// ownbar：每個圖示各自是一顆直徑 d 的圓，圓與圓相切，外框合成同一個膠囊（墨線、硬陰影）。
/// 膠囊的寬 = 圓數 × d，高 = d；陰影的位移留在盒子外面（和 InkPress 一樣讓出 inkLine／inkShiftY）。
/// 按下（任一顆）時整條往陰影方向沉、陰影收起、透明度 .72，放開後回彈，和 iOS 的 InkPress 一致。
class OwnBar extends StatefulWidget {
  const OwnBar({super.key, required this.children, this.d = 44, this.fill});
  /// 每一項都是一顆圓裡的按鈕（Tap(dim: false) + Center(Icon)），會被放進 d×d 的格子
  final List<Widget> children;
  final double d;
  final Color? fill;

  /// 給 MorphMenu 的 closedSize 用：n 顆圓的膠囊連同陰影讓出的空間
  static Size sizeFor(int n, {double d = 44}) =>
      Size(d * n + inkLine, d + inkShiftY);

  @override
  State<OwnBar> createState() => _OwnBarState();
}

class _OwnBarState extends State<OwnBar> {
  bool _down = false;
  void _set(bool v) {
    if (mounted && v != _down) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final d = widget.d;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: Padding(
        padding: const EdgeInsets.only(right: inkLine, bottom: inkShiftY),
        child: TweenAnimationBuilder<Offset>(
          tween: Tween(end: _down ? inkShift : Offset.zero),
          duration: Duration(milliseconds: _down ? 50 : 120),
          curve: Curves.easeOut,
          builder: (_, o, child) => Transform.translate(offset: o, child: child),
          child: AnimatedOpacity(
            duration: Duration(milliseconds: _down ? 50 : 160),
            opacity: _down ? .72 : 1,
            // DecoratedBox 不內縮子元件（Container 會把邊線 1.5 當 padding，圓就會被擠出溢出）
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: widget.fill ?? p.card,
                shape: inkShape(d / 2, outline: p.inkOutline),
                shadows: _down
                    ? const []
                    : [BoxShadow(color: p.inkShadow, offset: inkShift, blurRadius: 0)],
              ),
              child: SizedBox(
                width: d * widget.children.length,
                height: d,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final c in widget.children) SizedBox(width: d, height: d, child: c),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 導覽列右上角的圖示按鈕
class BarIcon extends StatelessWidget {
  const BarIcon({super.key, required this.icon, this.onTap, this.label, this.color});
  final IconData icon;
  final VoidCallback? onTap;
  final String? label;
  /// 圖示顏色；沒給就用 CircleBtn 的預設（墨色）
  final Color? color;
  @override
  Widget build(BuildContext context) =>
      // 和 ownbar 的圓同高（44），頁首的圓鈕和膠囊才會一致
      CircleBtn(icon: icon, onTap: onTap, label: label, size: 44, color: color);
}

/// 區塊卡片：墨線外框＋硬邊位移陰影（和 iOS 的 .card() 相同）
class CardBox extends StatelessWidget {
  const CardBox({
    super.key,
    required this.child,
    this.padding = 18,
    this.radius = Radii.section,
  });
  final Widget child;
  final double padding, radius;
  @override
  Widget build(BuildContext context) => InkBox(
    radius: radius,
    child: Padding(
      padding: EdgeInsets.all(padding),
      child: SizedBox(width: double.infinity, child: child),
    ),
  );
}

// MARK: 頁面

class _BarDelegate extends SliverPersistentHeaderDelegate {
  _BarDelegate(this.extent, this.child);
  final double extent;
  final Widget child;
  @override
  double get minExtent => extent;
  @override
  double get maxExtent => extent;
  @override
  Widget build(BuildContext c, double shrink, bool overlaps) => child;
  @override
  bool shouldRebuild(_BarDelegate old) => true;
}

/// 分頁的主畫面：大標題，往上捲時標題收進導覽列
class LargePage extends StatefulWidget {
  const LargePage({
    super.key,
    required this.title,
    required this.slivers,
    this.actions = const [],
    this.search,
    this.topInset,
  });
  final String title;
  final List<Widget> slivers;
  final List<Widget> actions;
  final Widget? search;
  /// 頁首按鈕離頂邊的距離。沒給就是狀態列高 + 6；sheet 裡狀態列已經被移除，要自己給（設定頁給 16，和右邊的距離一樣）
  final double? topInset;
  @override
  State<LargePage> createState() => _LargePageState();
}

class _LargePageState extends State<LargePage> {
  final _scroll = ScrollController();
  bool _collapsed = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_sync);
  }

  void _sync() {
    if (!mounted || !_scroll.hasClients) return;
    final c = _scroll.offset > 36;
    if (c != _collapsed) setState(() => _collapsed = c);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    // sheet 裡狀態列已被移除（top 為 0），這時離頂 16，和左右的 16 一樣才會等距
    final barTop = widget.topInset ?? (top > 0 ? top + 6 : 16);
    return PaperBackground(
      // 內容變短（例如切到「清單」）時位置會被校正，但不會通知 controller
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: (_) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
          return false;
        },
        child: CustomScrollView(
          controller: _scroll,
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverPersistentHeader(
              pinned: true,
              delegate: _BarDelegate(
                barTop + 54,
                PaperBackground(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, barTop, 16, 6),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        AnimatedOpacity(
                          duration: const Duration(milliseconds: 150),
                          opacity: _collapsed ? 1 : 0,
                          child: Text(
                            widget.title,
                            style: ts(F.headline, w: w6),
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final a in widget.actions)
                                Padding(
                                  padding: const EdgeInsets.only(left: 8),
                                  child: a,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Text(widget.title, style: ts(F.largeTitle, w: w7)),
              ),
            ),
            if (widget.search != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: widget.search,
                ),
              ),
            ...widget.slivers,
            SliverToBoxAdapter(
              child: SizedBox(height: BottomInset.of(context)),
            ),
          ],
        ),
      ),
    );
  }
}

/// 推進來的頁面或底部頁面：上面一條導覽列，內容可捲動
class NavPage extends StatefulWidget {
  const NavPage({
    super.key,
    this.title,
    this.titleWidget,
    required this.slivers,
    this.actions = const [],
    this.close = false,
    this.leading,
    this.search,
    this.bottom,
    this.scrollTitle = false,
  });
  final String? title;
  final Widget? titleWidget;
  final List<Widget> slivers;
  final List<Widget> actions;
  final bool close;
  final Widget? leading, search, bottom;
  // 捲動超過一小段後，導覽列才浮出標題（付費頁等有大標題的頁面用）
  final bool scrollTitle;

  @override
  State<NavPage> createState() => _NavPageState();
}

class _NavPageState extends State<NavPage> {
  final _scroll = ScrollController();
  bool _scrolled = false;

  @override
  void initState() {
    super.initState();
    if (widget.scrollTitle) _scroll.addListener(_onScroll);
  }

  void _onScroll() {
    final v = _scroll.hasClients && _scroll.offset > 90;
    if (v != _scrolled) setState(() => _scrolled = v);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 一律讓開狀態列：底部頁面（presentSheet）已經拿掉上方留白，這裡就是 0；
    // 從底部頁面推出來的全螢幕頁面（例如課文書架）才不會把返回鍵放到狀態列底下
    final top = MediaQuery.paddingOf(context).top;
    // sheet 裡 top 為 0，離頂 16（和左右一樣）；一般頁面是狀態列 + 8
    final barTop = top > 0 ? top + 8 : 16.0;
    final canPop = Navigator.of(context).canPop();
    return PaperBackground(
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            Container(
              height: barTop + 52,
              // 內容高度要 ≥ 46：圓鈕實際是 43 + 墨線陰影的 2 = 45，不夠高會被壓成橢圓（和 LargePage 的 60 一致）
              padding: EdgeInsets.fromLTRB(16, barTop, 16, 6),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 92),
                    child: widget.scrollTitle
                        // 大標題捲走後才在導覽列淡入（iOS 付費頁的做法）
                        ? AnimatedOpacity(
                            opacity: _scrolled ? 1 : 0,
                            duration: const Duration(milliseconds: 200),
                            child: Text(
                              widget.title ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ts(F.headline, w: w6),
                            ),
                          )
                        : widget.titleWidget ??
                              Text(
                                widget.title ?? '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ts(F.headline, w: w6),
                              ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child:
                        widget.leading ??
                        (canPop
                            ? CircleBtn(
                                icon: widget.close
                                    ? Icons.close_rounded
                                    : Icons.arrow_back_ios_new_rounded,
                                label: widget.close ? '關閉' : '返回',
                                size: 44,
                                onTap: () => Navigator.of(context).maybePop(),
                              )
                            : const SizedBox.shrink()),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final a in widget.actions)
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: a,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: CustomScrollView(
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                controller: _scroll,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  if (widget.search != null)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                        child: widget.search,
                      ),
                    ),
                  ...widget.slivers,
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: widget.bottom != null ? 12 : BottomInset.of(context),
                    ),
                  ),
                ],
              ),
            ),
            ?widget.bottom,
          ],
        ),
      ),
    );
  }
}

/// 導覽列右上的文字按鈕（完成、取消）
class BarText extends StatelessWidget {
  const BarText(this.label, {super.key, this.onTap, this.bold = true});
  final String label;
  final VoidCallback? onTap;
  final bool bold;
  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      child: Text(
        label,
        style: ts(
          F.headline,
          w: bold ? w6 : null,
          c: Palette.of(context).accent,
        ),
      ),
    ),
  );
}

Route<T> slideRoute<T>(Widget page) => PageRouteBuilder<T>(
  transitionDuration: const Duration(milliseconds: 320),
  reverseTransitionDuration: const Duration(milliseconds: 260),
  pageBuilder: (_, _, _) => Readable(child: page),
  transitionsBuilder: (_, a, b, child) => SlideTransition(
    position: Tween(
      begin: const Offset(1, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
    child: SlideTransition(
      position: Tween(
        begin: Offset.zero,
        end: const Offset(-.25, 0),
      ).animate(CurvedAnimation(parent: b, curve: Curves.easeOutCubic)),
      child: child,
    ),
  ),
);

Future<T?> pushPage<T>(BuildContext c, Widget page) =>
    Navigator.of(c).push<T>(slideRoute(page));

/// 全螢幕蓋上來（練習、考古題）
Future<T?> presentFull<T>(BuildContext c, Widget page) =>
    Navigator.of(c, rootNavigator: true).push<T>(
      PageRouteBuilder<T>(
        transitionDuration: const Duration(milliseconds: 380),
        reverseTransitionDuration: const Duration(milliseconds: 280),
        pageBuilder: (ctx, _, _) => Material(
          color: Palette.of(ctx).bg,
          child: Readable(child: page),
        ),
        transitionsBuilder: (_, a, _, child) => SlideTransition(
          position: Tween(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          child: child,
        ),
      ),
    );

/// 底部頁面。height 沒給就是接近全螢幕
Future<T?> presentSheet<T>(
  BuildContext c,
  Widget Function(BuildContext) builder, {
  double? height,
}) {
  final media = MediaQuery.of(c);
  return showModalBottomSheet<T>(
    context: c,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Palette.of(c).bg,
    clipBehavior: Clip.antiAlias,
    constraints: const BoxConstraints(maxWidth: 640),
    // 頂部是超圓角（和 iOS 的 continuous 圓角一樣），底下直的
    shape: const SquircleBorder(radius: Radii.section, topOnly: true),
    builder: (ctx) {
      final keyboard = MediaQuery.viewInsetsOf(ctx).bottom;
      final full = media.size.height - media.padding.top - 12;
      return Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: SizedBox(
          height: min(
            height == null ? full : height + media.padding.bottom,
            full - keyboard,
          ),
          child: MediaQuery.removePadding(
            context: ctx,
            removeTop: true,
            child: builder(ctx),
          ),
        ),
      );
    },
  );
}

// MARK: 分組清單（iOS 的 insetGrouped）

/// 一個分組：可以直接給 children，或給 count + builder（幾千筆的字庫用這個才不會卡）
class Sec extends StatelessWidget {
  const Sec({
    super.key,
    this.header,
    this.footer,
    this.children,
    this.count,
    this.builder,
    this.headerWidget,
  });
  final String? header, footer;
  final Widget? headerWidget;
  final List<Widget>? children;
  final int? count;
  final Widget Function(BuildContext, int)? builder;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final n = children?.length ?? count ?? 0;
    final list = children;
    return SliverMainAxisGroup(
      slivers: [
        if (header != null || headerWidget != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(32, 0, 32, 7),
              child:
                  headerWidget ??
                  Text(
                    header!,
                    style: ts(F.sub, w: w6, c: p.sec),
                  ),
            ),
          ),
        if (list != null)
          // 一組列共用一張墨線卡片，列與列之間用細分隔線（iOS 的 SectionBox）
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverToBoxAdapter(
              child: InkBox(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < n; i++) ...[
                      list[i],
                      if (i < n - 1)
                        Padding(
                          padding: const EdgeInsets.only(left: 16),
                          child: Container(height: .5, color: p.separator),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          )
        else
          // 幾千筆的字庫：整組共用一張墨線卡片（iOS 的 SectionBox 包 LazyVStack），列只建出看得到的部分
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: DecoratedSliver(
              decoration: ShapeDecoration(color: p.card, shadows: [
                  BoxShadow(color: p.inkShadow, offset: inkShift, blurRadius: 0),
                ], shape: SquircleBorder(radius: Radii.section, side: BorderSide(color: p.inkOutline, width: inkLine))),
              sliver: SliverPadding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                sliver: SliverList.separated(
                  itemCount: n,
                  itemBuilder: builder!,
                  separatorBuilder: (_, _) => Padding(
                    padding: const EdgeInsets.only(left: 16),
                    child: Container(height: .5, color: p.separator),
                  ),
                ),
              ),
            ),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(32, footer != null ? 7 : 0, 32, 26),
            child: footer != null
                ? Text(footer!, style: ts(F.foot, c: p.sec))
                : null,
          ),
        ),
      ],
    );
  }
}

/// 清單的一列：左圖示、標題＋副標、右側內容、箭頭
class RowTile extends StatelessWidget {
  const RowTile({
    super.key,
    this.leading,
    this.title,
    this.titleWidget,
    this.subtitle,
    this.trailing,
    this.value,
    this.chevron = false,
    this.onTap,
    this.titleColor,
    this.titleStyle,
    this.leadingWidth = 28,
    this.subtitleLines = 1,
  });
  final Widget? leading, titleWidget, trailing;
  final String? title, subtitle, value;
  final bool chevron;
  final VoidCallback? onTap;
  final Color? titleColor;
  final TextStyle? titleStyle;
  final double leadingWidth;
  final int subtitleLines;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 50),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Row(
          children: [
            if (leading != null) ...[
              SizedBox(
                width: leadingWidth,
                child: Center(child: leading),
              ),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  titleWidget ??
                      Text(
                        title ?? '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: titleStyle ?? ts(F.body, c: titleColor ?? p.ink),
                      ),
                  if (subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        subtitle!,
                        maxLines: subtitleLines,
                        overflow: TextOverflow.ellipsis,
                        style: ts(F.cap, c: p.sec),
                      ),
                    ),
                ],
              ),
            ),
            if (value != null) ...[
              const SizedBox(width: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 190),
                child: Text(
                  value!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ts(F.body, c: p.sec),
                ),
              ),
            ],
            if (trailing != null) ...[const SizedBox(width: 10), trailing!],
            if (chevron) ...[
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded, size: 20, color: p.ter),
            ],
          ],
        ),
      ),
    );
    return onTap == null ? row : Tap(onTap: onTap, dim: false, child: row);
  }
}

class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.icon,
  });
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => RowTile(
    title: title,
    leading: icon == null
        ? null
        : Icon(icon, size: 21, color: Palette.of(context).accent),
    trailing: Switch(value: value, onChanged: onChanged),
  );
}

class SwipeAction {
  const SwipeAction(this.label, this.icon, this.color, this.onTap);
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
}

/// 往左滑露出動作按鈕（刪除、喜歡）
class SwipeRow extends StatefulWidget {
  const SwipeRow({super.key, required this.actions, required this.child});
  final List<SwipeAction> actions;
  final Widget child;
  @override
  State<SwipeRow> createState() => _SwipeRowState();
}

class _SwipeRowState extends State<SwipeRow>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  double get _width => widget.actions.length * 78.0;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onHorizontalDragUpdate: (d) => _c.value -= d.primaryDelta! / _width,
      onHorizontalDragEnd: (d) {
        final open =
            d.primaryVelocity! < -200 ||
            (d.primaryVelocity! < 200 && _c.value > .5);
        _c.animateTo(open ? 1 : 0, curve: Curves.easeOut);
      },
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) => Stack(
          children: [
            if (_c.value > 0)
              Positioned.fill(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: SizedBox(
                    width: _width * _c.value,
                    child: Row(
                      children: [
                        for (final a in widget.actions)
                          Expanded(
                            child: Tap(
                              dim: false,
                              onTap: () {
                                _c.value = 0;
                                a.onTap();
                              },
                              // 墨線小方塊，跟 iOS 的 SwipeToDeleteRow 一樣（不是整格塗色）
                              child: Container(
                                margin: const EdgeInsets.all(4),
                                decoration: inkDecoration(
                                  Palette.of(context),
                                  fill: a.color,
                                  radius: Radii.md,
                                ),
                                child: OverflowBox(
                                  maxWidth: 78,
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        a.icon,
                                        color: Colors.white,
                                        size: 20,
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        a.label,
                                        maxLines: 1,
                                        style: ts(
                                          F.cap,
                                          w: w6,
                                          c: Colors.white,
                                        ),
                                      ),
                                    ],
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
            Transform.translate(
              offset: Offset(-_width * _c.value, 0),
              child: child,
            ),
          ],
        ),
        // 不塗底色：底色是外面卡片的墨線圓角，塗了會把卡片邊線蓋掉
        child: widget.child,
      ),
    );
  }
}

class SearchBox extends StatelessWidget {
  const SearchBox({
    super.key,
    required this.controller,
    required this.hint,
    this.onChanged,
    this.onSubmit,
    this.focus,
  });
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged, onSubmit;
  final FocusNode? focus;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return InkBox(
      radius: 22,
      child: Container(
      height: 44,
      padding: const EdgeInsets.only(left: 12, right: 4),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 21, color: p.sec),
          const SizedBox(width: 6),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focus,
              onChanged: onChanged,
              onSubmitted: onSubmit,
              textInputAction: TextInputAction.search,
              autocorrect: false,
              enableSuggestions: false,
              style: ts(F.body, c: p.ink),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: hint,
                hintStyle: ts(F.body, c: p.sec),
              ),
            ),
          ),
          ListenableBuilder(
            listenable: controller,
            builder: (_, _) => controller.text.isEmpty
                ? const SizedBox(width: 8)
                : Tap(
                    label: '清除',
                    onTap: () {
                      controller.clear();
                      onChanged?.call('');
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(Icons.cancel_rounded, size: 18, color: p.sec),
                    ),
                  ),
          ),
        ],
      ),
    ),
    );
  }
}

/// iOS 的分段控制
/// 分段選擇器（對應 iOS 的 OutlinedSegmentedPicker）：膠囊軌道＋墨線硬陰影，
/// 選取條是主題色膠囊，選中的字改用反白色（遮罩），支援點擊與橫向拖曳跟隨。
class Segmented<T> extends StatefulWidget {
  const Segmented({
    super.key,
    required this.items,
    required this.value,
    required this.onChanged,
    this.height = 40,
  });
  final List<(T, String)> items;
  final T value;
  final ValueChanged<T> onChanged;
  final double height;
  @override
  State<Segmented<T>> createState() => _SegmentedState<T>();
}

class _SegmentedState<T> extends State<Segmented<T>> {
  static const _pad = 2.0;
  double? _dragX;
  bool _pressing = false;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final count = max(1, widget.items.length);
    final selected = max(0, widget.items.indexWhere((e) => e.$1 == widget.value));
    final h = widget.height;
    return Padding(
      // 硬陰影要留在外面（iOS 的 .padding(.trailing, 1.5).padding(.bottom, 2)）
      padding: const EdgeInsets.only(right: inkLine, bottom: inkShiftY),
      child: LayoutBuilder(
        builder: (context, c) {
          // 外框的邊線會讓內層（Stack）左右各少 inkLine，格子要用內層寬度算，不然最右邊的膠囊會頂到外框
          final w = c.maxWidth - inkLine * 2;
          final slotW = (w - _pad * 2) / count;
          final minX = _pad + slotW / 2, maxX = w - _pad - slotW / 2;
          int indexAt(double x) => ((x - _pad) / slotW).floor().clamp(0, count - 1);
          final restX = _pad + (selected + 0.5) * slotW;
          final pillX = (_dragX ?? restX).clamp(minX, maxX).toDouble();
          final scale = _pressing ? 1.08 : 1.0;

          Widget labels(Color color) => Padding(
                padding: const EdgeInsets.all(_pad),
                child: Row(
                  children: [
                    for (final (_, label) in widget.items)
                      Expanded(
                        child: Center(
                          child: Text(
                            label,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.fade,
                            style: ts(F.sub, w: w6, c: color),
                          ),
                        ),
                      ),
                  ],
                ),
              );

          return TweenAnimationBuilder<double>(
            // 拖曳時立刻跟手，放開或點擊時用彈簧感的短動畫滑到目標
            tween: Tween(begin: pillX, end: pillX),
            duration: Duration(milliseconds: _dragX == null ? 220 : 0),
            curve: Curves.easeOutCubic,
            builder: (_, x, __) {
              final pillW = slotW * scale;
              final pillLeft = x - pillW / 2;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => widget.onChanged(widget.items[indexAt(d.localPosition.dx)].$1),
                onHorizontalDragStart: (d) => setState(() {
                  _pressing = true;
                  _dragX = d.localPosition.dx.clamp(minX, maxX).toDouble();
                }),
                onHorizontalDragUpdate: (d) => setState(() => _dragX = d.localPosition.dx.clamp(minX, maxX).toDouble()),
                onHorizontalDragEnd: (_) {
                  final i = indexAt(_dragX ?? restX);
                  setState(() {
                    _dragX = null;
                    _pressing = false;
                  });
                  widget.onChanged(widget.items[i].$1);
                },
                onHorizontalDragCancel: () => setState(() {
                  _dragX = null;
                  _pressing = false;
                }),
                child: Container(
                  height: h,
                  decoration: ShapeDecoration(
                    color: Color.alphaBlend(p.fill, p.card),
                    shape: StadiumBorder(side: BorderSide(color: p.inkOutline, width: inkLine)),
                    shadows: [BoxShadow(color: p.inkShadow, offset: inkShift, blurRadius: 0)],
                  ),
                  child: Stack(
                    children: [
                      labels(p.ink),
                      Positioned(
                        left: pillLeft,
                        width: pillW,
                        top: _pad,
                        bottom: _pad,
                        child: DecoratedBox(
                          decoration: ShapeDecoration(
                            color: p.accent.withValues(alpha: _pressing ? .8 : .94),
                            shape: const StadiumBorder(),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: ClipPath(
                          clipper: _PillClipper(pillLeft, pillW, _pad),
                          child: labels(p.onAccent),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// 只留下選取條範圍內的文字（白字蓋在膠囊上），形狀跟 Segmented 的膠囊一致
class _PillClipper extends CustomClipper<Path> {
  _PillClipper(this.left, this.width, this.inset);
  final double left, width, inset;
  // 用實際的子層高度算（外框的邊線會讓內層比 h 少一截，不能用 h/2 置中）
  @override
  Path getClip(Size size) =>
      const StadiumBorder().getOuterPath(Rect.fromLTWH(left, inset, width, size.height - inset * 2));
  @override
  bool shouldReclip(_PillClipper old) => old.left != left || old.width != width || old.inset != inset;
}

/// iOS 的單色插畫（Assets 的 Illus*／Tier*，SVG 用主題色著色）
class Illus extends StatelessWidget {
  const Illus(this.name, {super.key, this.size = 96, this.color});
  final String name;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/illus/$name.svg',
    width: size,
    height: size,
    colorFilter: ColorFilter.mode(
      color ?? Palette.of(context).sec,
      BlendMode.srcIn,
    ),
  );
}

/// iOS 的 juango.flame（SVG，主題色著色）：連續天數用。寬高比跟 SVG 的 viewBox 一樣
class Flame extends StatelessWidget {
  const Flame({super.key, this.size = 24, this.color});
  final double size;
  final Color? color;
  static const _aspect = 100.4 / 132.08;
  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/icons/juango_flame.svg',
    width: size * _aspect,
    height: size,
    colorFilter: ColorFilter.mode(
      color ?? Palette.of(context).accent,
      BlendMode.srcIn,
    ),
  );
}

/// iOS 的 juango.* SVG 圖示（assets/icons/juango_NAME.svg），用單色著色，框內置中
class SymbolIcon extends StatelessWidget {
  const SymbolIcon(this.name, {super.key, this.size = 24, this.color});
  final String name;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/icons/juango_$name.svg',
    width: size,
    height: size,
    colorFilter: ColorFilter.mode(
      color ?? Palette.of(context).sec,
      BlendMode.srcIn,
    ),
  );
}

/// iOS 的 IllusStamp：墨線小方塊，裡面放插畫。filled 時底色用主題色、插畫反白
class IllusStamp extends StatelessWidget {
  const IllusStamp(
    this.name, {
    super.key,
    this.size = 56,
    this.tint,
    this.filled = false,
  });
  final String name;
  final double size;
  final Color? tint;
  final bool filled;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final box = size + 18;
    final accent = tint ?? p.accent;
    // 跟其他墨線元件同一套：超圓角外框 + 硬陰影（inkDecoration），不再自己疊一個圓角陰影方塊
    return Padding(
      padding: const EdgeInsets.only(right: inkLine, bottom: inkShiftY),
      child: Container(
        width: box,
        height: box,
        alignment: Alignment.center,
        decoration: inkDecoration(
          p,
          fill: filled ? accent : p.card,
          radius: box * .28,
        ),
        child: Illus(
          name,
          size: size,
          color: filled ? p.onAccent : accent,
        ),
      ),
    );
  }
}

/// 單字對戰 1～6 段位的粗線條硬陰影徽章（對應 iOS 的 TierBadge）：實心位移陰影、粗輪廓、中間放段位圖騰
class TierBadge extends StatelessWidget {
  const TierBadge(
    this.tier, {
    super.key,
    this.size = 24,
    this.active = true,
    this.framed = false,
  });
  final int tier;
  final double size;
  final bool active, framed;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final clamped = tier.clamp(1, 6);
    final badge = framed ? size + 12 : size;
    final stroke = max(1.5, badge * .065);
    final offset = max(1.0, badge * .045);
    final ink = p.ink.withValues(alpha: active ? .88 : .45);
    return SizedBox(
      width: badge + offset,
      height: badge + offset,
      child: Stack(
        children: [
          Positioned(
            left: offset,
            top: offset,
            width: badge,
            height: badge,
            child: DecoratedBox(
              decoration: BoxDecoration(shape: BoxShape.circle, color: ink),
            ),
          ),
          Positioned(
            left: 0,
            top: 0,
            width: badge,
            height: badge,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: active ? p.accent : p.card,
                border: Border.all(color: ink, width: stroke),
              ),
              child: Center(
                child: Illus(
                  'Tier$clamped',
                  size: badge * .56,
                  color: active ? p.onAccent : ink,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 和 iOS 的 EmptyState 對應的插畫：同樣的圖示會換成同一張插畫
String? illusForIcon(IconData icon) {
  if (icon == Icons.search_rounded || icon == Icons.filter_alt_off_rounded) {
    return 'IllusSearch';
  }
  if (icon == Icons.schedule_rounded) return 'IllusClock';
  if (icon == Icons.check_circle_outline_rounded) return 'IllusCelebrate';
  if (icon == Icons.inbox_outlined ||
      icon == Icons.auto_stories_outlined ||
      icon == Icons.menu_book_outlined ||
      icon == Icons.document_scanner_outlined ||
      icon == Icons.document_scanner_rounded) {
    return 'IllusBooks';
  }
  return null;
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.title, {super.key, required this.icon, this.message});
  final String title;
  final IconData icon;
  final String? message;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final illus = illusForIcon(icon);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 36),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // iOS：插畫放進小印章（IllusStamp），沒有插畫的圖示用 44 的大圖示
          if (illus != null)
            IllusStamp(illus, size: 68)
          else
            Icon(icon, size: 44, color: p.sec),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: ts(F.title3, w: w7),
          ),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: ts(F.sub, c: p.sec),
            ),
          ],
        ],
      ),
    );
  }
}

// MARK: 選單與對話框

class MenuEntry {
  const MenuEntry(
    this.title, {
    this.subtitle,
    this.icon,
    this.checked = false,
    this.destructive = false,
    this.header = false,
    this.keepOpen = false,
    this.onTap,
  });
  final String title;
  final String? subtitle;
  final IconData? icon;
  final bool checked, destructive;

  /// 分組標題（iOS 選單的 Section），不能點
  final bool header;

  /// 點了不關選單（iOS 的 closes: false，例如篩選）
  final bool keepOpen;
  final VoidCallback? onTap;
}

/// 選單底色跟著主題（和 App 的卡片同色），不用系統灰
Color menuSurface(Palette p) => p.card;

/// 從按鈕的位置彈出選單。context 要是按鈕自己的
Future<void> showAppMenu(BuildContext context, List<MenuEntry> entries) async {
  final p = Palette.of(context);
  final box = context.findRenderObject() as RenderBox;
  final overlay =
      Navigator.of(
            context,
            rootNavigator: true,
          ).overlay!.context.findRenderObject()
          as RenderBox;
  final rect = Rect.fromPoints(
    box.localToGlobal(Offset(0, box.size.height + 6), ancestor: overlay),
    box.localToGlobal(
      box.size.bottomRight(const Offset(0, 6)),
      ancestor: overlay,
    ),
  );
  final i = await showMenu<int>(
    context: context,
    useRootNavigator: true,
    position: RelativeRect.fromRect(rect, Offset.zero & overlay.size),
    color: menuSurface(p),
    elevation: 0,
    constraints: const BoxConstraints(minWidth: 220, maxWidth: 300),
    shape: SquircleBorder(radius: Radii.section, side: BorderSide(color: p.inkOutline, width: 1.5)),
    items: [
      for (final (i, e) in entries.indexed)
        if (e.header)
          PopupMenuItem<int>(
            enabled: false,
            height: 30,
            child: Text(
              e.title,
              style: ts(F.cap, w: w6, c: p.sec),
            ),
          )
        else
          PopupMenuItem<int>(
            value: i,
            height: 46,
            child: Row(
              children: [
                SizedBox(
                  width: 24,
                  child: e.checked
                      ? Icon(Icons.check_rounded, size: 18, color: p.ink)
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
    ],
  );
  if (i != null) entries[i].onTap?.call();
}

/// 點了會跳選單的元件
class MenuBtn extends StatelessWidget {
  const MenuBtn({
    super.key,
    required this.entries,
    required this.child,
    this.label,
  });
  final List<MenuEntry> Function() entries;
  final Widget child;
  final String? label;
  @override
  Widget build(BuildContext context) => Builder(
    builder: (c) =>
        Tap(label: label, onTap: () => showAppMenu(c, entries()), child: child),
  );
}

class AlertAction {
  const AlertAction(
    this.label, {
    this.onTap,
    this.destructive = false,
    this.bold = false,
  });
  final String label;
  final VoidCallback? onTap;
  final bool destructive, bold;
}

Future<void> showAlert(
  BuildContext c,
  String title, {
  String? message,
  List<AlertAction> actions = const [AlertAction('好', bold: true)],
}) {
  return showDialog(
    context: c,
    useRootNavigator: true,
    builder: (ctx) =>
        _AlertBox(title: title, message: message, actions: actions),
  );
}

class _AlertBox extends StatelessWidget {
  const _AlertBox({required this.title, this.message, required this.actions});
  final String title;
  final String? message;
  final List<AlertAction> actions;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    // iOS 的 alert：墨線卡片、置中標題與說明。兩個以內並排膠囊按鈕（主要動作用主題色）；
    // 三個以上改成直排，和 iOS 一樣，長標籤才不會擠壞
    final stacked = actions.length > 2;
    PillButton btn(AlertAction a) => PillButton(
      height: 46,
      label: a.label,
      fill: a.destructive || !a.bold ? null : p.accent,
      fg: a.destructive
          ? p.destructive
          : a.bold
          ? p.onAccent
          : p.ink,
      onTap: () {
        Navigator.of(context).pop();
        a.onTap?.call();
      },
    );
    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: InkBox(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: ts(F.headline, w: w7, c: p.ink),
              ),
              if (message != null) ...[
                const SizedBox(height: 8),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: ts(F.foot, c: p.sec),
                ),
              ],
              const SizedBox(height: 18),
              if (stacked)
                Column(
                  children: [
                    for (final (i, a) in actions.indexed) ...[
                      if (i > 0) const SizedBox(height: 8),
                      SizedBox(width: double.infinity, child: btn(a)),
                    ],
                  ],
                )
              else
                Row(
                  children: [
                    for (final (i, a) in actions.indexed) ...[
                      if (i > 0) const SizedBox(width: 10),
                      Expanded(child: btn(a)),
                    ],
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 確認動作：左邊「取消」、右邊確認
Future<void> confirmAction(
  BuildContext c,
  String title, {
  String? message,
  required String label,
  required VoidCallback onConfirm,
  bool destructive = true,
}) {
  return showAlert(
    c,
    title,
    message: message,
    actions: [
      const AlertAction('取消'),
      AlertAction(
        label,
        onTap: onConfirm,
        destructive: destructive,
        bold: !destructive,
      ),
    ],
  );
}

/// 選一個動作：底部面板列出幾個選項加「取消」（iOS 有多個按鈕的 confirmationDialog）
Future<void> chooseAction(
  BuildContext c,
  String title, {
  String? message,
  required List<AlertAction> actions,
}) {
  final p = Palette.of(c);
  return showModalBottomSheet(
    context: c,
    useRootNavigator: true,
    // 矮螢幕上選項多時要能超過預設高度、可以捲
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => SafeArea(
      child: Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.all(18),
        decoration: inkDecoration(p, fill: Color.alphaBlend(menuSurface(p), p.card), radius: Radii.section),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: ts(F.headline, w: w6, c: p.ink),
              ),
              if (message != null) ...[
                const SizedBox(height: 6),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: ts(F.foot + 1, c: p.sec),
                ),
              ],
              const SizedBox(height: 16),
              for (final a in actions) ...[
                PillButton(
                  label: a.label,
                  fg: a.destructive
                      ? p.destructive
                      : (a.bold ? p.onAccent : p.accent),
                  fill: a.bold ? p.accent : null,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    a.onTap?.call();
                  },
                ),
                const SizedBox(height: 8),
              ],
              PillButton(label: '取消', onTap: () => Navigator.of(ctx).pop()),
            ],
          ),
        ),
      ),
    ),
  );
}

/// 輸入一行文字（建立清單）
Future<void> promptText(
  BuildContext c,
  String title, {
  required String hint,
  required String confirm,
  required bool Function(String) valid,
  required ValueChanged<String> onDone,
  String initial = '',
  String? message,
}) {
  return showDialog(
    context: c,
    useRootNavigator: true,
    builder: (_) => _PromptBox(
      title: title,
      hint: hint,
      confirm: confirm,
      valid: valid,
      onDone: onDone,
      initial: initial,
      message: message,
    ),
  );
}

class _PromptBox extends StatefulWidget {
  const _PromptBox({
    required this.title,
    required this.hint,
    required this.confirm,
    required this.valid,
    required this.onDone,
    this.initial = '',
    this.message,
  });
  final String title, hint, confirm, initial;

  /// 標題下面的說明（iOS alert 的 message）
  final String? message;
  final bool Function(String) valid;
  final ValueChanged<String> onDone;
  @override
  State<_PromptBox> createState() => _PromptBoxState();
}

class _PromptBoxState extends State<_PromptBox> {
  late final _c = TextEditingController(text: widget.initial);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final ok = widget.valid(_c.text);
    return Dialog(
      backgroundColor: menuSurface(p),
      insetPadding: const EdgeInsets.symmetric(horizontal: 44),
      shape: SquircleBorder(radius: Radii.section),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.title, style: ts(F.headline, w: w6)),
            if (widget.message != null) ...[
              const SizedBox(height: 6),
              Text(
                widget.message!,
                textAlign: TextAlign.center,
                style: ts(F.foot + 1, c: p.sec),
              ),
            ],
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: inkDecoration(
                p,
                fill: Color.alphaBlend(p.fill, p.card),
                radius: Radii.md,
              ),
              child: TextField(
                controller: _c,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                style: ts(F.body, c: p.ink),
                decoration: InputDecoration(
                  hintText: widget.hint,
                  hintStyle: ts(F.body, c: p.sec),
                  isDense: true,
                  border: InputBorder.none,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: PillButton(
                    label: '取消',
                    height: 44,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: PillButton(
                    label: widget.confirm,
                    height: 44,
                    fill: p.accent,
                    fg: p.onAccent,
                    onTap: ok
                        ? () {
                            Navigator.of(context).pop();
                            widget.onDone(_c.text.trim());
                          }
                        : null,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// MARK: 單字相關的小元件

final _punct = RegExp(r'^[\p{P}\p{S}]+|[\p{P}\p{S}]+$', unicode: true);
String stripPunct(String s) => s.replaceAll(_punct, '');

/// 例句：每個英文字都能點來查，單字本身用實線加粗標出
class TappableSentence extends StatefulWidget {
  const TappableSentence({
    super.key,
    required this.sentence,
    this.highlight = '',
    this.style,
    required this.onTap,
    this.echo,
  });
  final String sentence, highlight;
  final TextStyle? style;
  final ValueChanged<String> onTap;
  // 字影顏色（iOS 的 .shadow(color: .sentenceEcho, x: 1, y: 1.5)），null 就不畫
  final Color? echo;
  @override
  State<TappableSentence> createState() => _TappableSentenceState();
}

class _TappableSentenceState extends State<TappableSentence> {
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

  /// 哪幾個詞是單字本身（"keep the project alive" 標 keep 和 alive，不標 the project）
  Set<int> _keys(List<String> tokens) {
    final re = widget.highlight.isEmpty
        ? null
        : WordMatch.pattern(widget.highlight);
    final m = re?.firstMatch(widget.sentence);
    if (m == null) return const {};
    final gaps = <(int, int)>[];
    var from = m.start;
    for (var g = 1; g <= m.groupCount; g++) {
      final text = m[g];
      if (text == null) continue;
      final at = widget.sentence.indexOf(text, from);
      if (at >= 0) {
        gaps.add((at, at + text.length));
        from = at + text.length;
      }
    }
    final keys = <int>{};
    var at = 0;
    for (final (i, t) in tokens.indexed) {
      final s = widget.sentence.indexOf(t, at);
      final e = s + t.length;
      at = e;
      if (s < m.end && e > m.start && !gaps.any((g) => s < g.$2 && e > g.$1))
        keys.add(i);
    }
    return keys;
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final p = Palette.of(context);
    final base = (widget.style ?? ts(F.title3, w: w6)).copyWith(height: 1.35);
    final tokens = widget.sentence
        .split(' ')
        .where((s) => s.isNotEmpty)
        .toList();
    final keys = _keys(tokens);
    final text = Text.rich(
      TextSpan(style: base, children: _spans(p, tokens, keys, live: true)),
    );
    final echo = widget.echo;
    if (echo == null) return text;
    // 字影（iOS 的 .shadow）：同一組 span 換成字影色再畫一次，位移 (1, 1.5)，字重和底線一起跟著；不給讀屏重複朗讀
    return Stack(
      children: [
        ExcludeSemantics(
          child: Transform.translate(
            offset: const Offset(1, 1.5),
            child: Text.rich(
              TextSpan(
                style: base,
                children: _spans(p, tokens, keys, live: false, color: echo),
              ),
            ),
          ),
        ),
        text,
      ],
    );
  }

  List<InlineSpan> _spans(
    Palette p,
    List<String> tokens,
    Set<int> keys, {
    required bool live,
    Color? color,
  }) {
    final spans = <InlineSpan>[];
    for (final (i, t) in tokens.indexed) {
      if (i > 0) spans.add(const TextSpan(text: ' '));
      final word = stripPunct(t);
      final key = keys.contains(i);
      TapGestureRecognizer? r;
      if (live && word.isNotEmpty) {
        r = TapGestureRecognizer()..onTap = () => widget.onTap(word);
        _recognizers.add(r);
      }
      spans.add(
        TextSpan(
          text: t,
          recognizer: r,
          style: TextStyle(
            color: color ?? p.accent,
            fontWeight: key ? w7 : null,
            decoration: TextDecoration.underline,
            decorationStyle: key
                ? TextDecorationStyle.solid
                : TextDecorationStyle.dotted,
            decorationColor:
                color ?? p.accent.withValues(alpha: key ? .9 : .35),
          ),
        ),
      );
    }
    return spans;
  }
}

class SpeakButton extends StatelessWidget {
  const SpeakButton(this.text, {super.key, this.size = 18});
  final String text;
  final double size;
  @override
  Widget build(BuildContext context) => Tap(
    label: '念出來',
    onTap: () => Speech.say(text),
    child: Padding(
      padding: const EdgeInsets.all(3),
      child: Icon(
        Icons.volume_up_rounded,
        size: size,
        color: Palette.of(context).accent,
      ),
    ),
  );
}

class DetailTag extends StatelessWidget {
  const DetailTag(this.text, {super.key, this.filled = false});
  final String text;
  final bool filled;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: ShapeDecoration(color: Color.alphaBlend(filled ? p.accent : p.accent.withValues(alpha: .1), p.card), shape: SquircleBorder(radius: Radii.sm, side: BorderSide.none)),
      child: Text(
        text,
        style: ts(F.cap, w: w7, c: filled ? p.onAccent : p.accent),
      ),
    );
  }
}

/// 例句區塊：淡底加左邊一條主題色
class QuoteBlock extends StatelessWidget {
  const QuoteBlock({super.key, required this.child, this.color});
  final Widget child;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = color ?? Palette.of(context).accent;
    return Stack(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: ShapeDecoration(color: Color.alphaBlend(c.withValues(alpha: .06), Palette.of(context).card), shape: SquircleBorder(radius: Radii.md, side: BorderSide.none)),
          child: child,
        ),
        Positioned(
          left: 0,
          top: 8,
          bottom: 8,
          width: 3,
          child: ColoredBox(color: c),
        ),
      ],
    );
  }
}

class Ring extends CustomPainter {
  Ring({
    required this.track,
    required this.parts,
    required this.width,
    this.round = false,
  });
  final Color track;

  /// (比例, 顏色)，從 12 點鐘方向接著畫
  final List<(double, Color)> parts;
  final double width;
  final bool round;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(width / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    canvas.drawArc(rect, 0, 2 * pi, false, paint..color = track);
    var start = -pi / 2;
    paint.strokeCap = round ? StrokeCap.round : StrokeCap.butt;
    for (final (v, c) in parts) {
      if (v <= 0) continue;
      canvas.drawArc(rect, start, v * 2 * pi, false, paint..color = c);
      start += v * 2 * pi;
    }
  }

  @override
  bool shouldRepaint(Ring old) => true;
}

/// 一輪結束的成績環
class ScoreRing extends StatelessWidget {
  const ScoreRing({
    super.key,
    required this.good,
    required this.unsure,
    required this.again,
  });
  final int good, unsure, again;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final total = max(1, good + unsure + again);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOut,
      builder: (_, t, child) => CustomPaint(
        painter: Ring(
          track: p.sec.withValues(alpha: .12),
          width: 16,
          parts: [
            (good / total * t, p.green),
            (unsure / total * t, p.orange),
            (again / total * t, p.accent),
          ],
        ),
        child: child,
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${(good / total * 100).round()}%', style: ts(40, w: w7)),
            Text(
              '一次就會',
              style: ts(F.cap, w: w6, c: p.sec),
            ),
          ],
        ),
      ),
    );
  }
}

/// 六階：未學到精通，柱子高度是每階的字數
class MasteryLadder extends StatelessWidget {
  const MasteryLadder({super.key, required this.distribution});
  final List<int> distribution;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final top = max(1, distribution.reduce(max));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('熟練階梯', style: ts(F.headline, w: w7)),
            ),
            Tap(
              label: '說明',
              onTap: () => showAlert(
                context,
                '熟練階梯',
                message: '答「會」往上爬一階，答「不會」退一階。\n初見 翻卡片 → 認得 英翻中 → 熟悉 中翻英 → 穩固 克漏字 → 精通 拼單字。\n爬到精通並再答對一次，就算真正學會。',
              ),
              child: Icon(Icons.help_outline_rounded, size: 21, color: p.sec),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < 6; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${distribution[i]}', style: ts(F.cap, w: w7)),
                    const SizedBox(height: 6),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      height: 8 + 62 * distribution[i] / top,
                      decoration: inkDecoration(p, fill: Color.alphaBlend(i == 0
                            ? p.sec.withValues(alpha: .18)
                            : p.accent.withValues(alpha: .25 + i * .15), p.card), radius: Radii.sm),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      levelNames[i],
                      style: ts(F.cap2, w: w6, c: p.sec),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// 勳章本體：外圈的金屬隨等級升級（銅、銀、金、白金、鑽石），中間是主題色和浮起來的圖示；點一下會翻一圈
class MedalCoin extends StatefulWidget {
  const MedalCoin({
    super.key,
    required this.tier,
    required this.glyph,
    this.size = 64,
  });
  final int tier;
  // 圖示：給顏色和大小，回傳 Widget（Material 或 SVG 都行）
  final Widget Function(Color color, double size) glyph;
  final double size;

  /// Material 圖示
  static Widget Function(Color, double) material(IconData i) =>
      (c, s) => Icon(i, size: s, color: c);

  /// iOS 的火焰（SVG）
  static Widget flame(Color c, double s) => Flame(size: s, color: c);

  static (Color, Color, Color) metal(int tier) {
    const m = [
      (0xFFF2C29A, 0xFFC27C47, 0xFF7A4421), // 銅
      (0xFFFFFFFF, 0xFFC3C9CF, 0xFF767E87), // 銀
      (0xFFFFF0A8, 0xFFDDAE34, 0xFF8E6610), // 金
      (0xFFF2FAFF, 0xFFAFCBD8, 0xFF5F7D8B), // 白金
      (0xFFF1E7FF, 0xFFB59DEE, 0xFF5A45A3), // 鑽石
    ];
    final t = m[tier.clamp(1, m.length) - 1];
    return (Color(t.$1), Color(t.$2), Color(t.$3));
  }

  @override
  State<MedalCoin> createState() => _MedalCoinState();
}

class _MedalCoinState extends State<MedalCoin>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  Widget _circle(double inset, Decoration d, {Widget? child}) =>
      Positioned.fill(
        child: Padding(
          padding: EdgeInsets.all(inset),
          child: DecoratedBox(decoration: d, child: child),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final size = widget.size, earned = widget.tier > 0;
    final (light, mid, dark) = MedalCoin.metal(widget.tier);
    final coin = SizedBox(
      width: size,
      height: size,
      child: earned
          ? Stack(
              children: [
                // 外圈：拉絲金屬，兩處反光
                _circle(
                  0,
                  BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: SweepGradient(
                      colors: [
                        light,
                        mid,
                        dark,
                        mid,
                        light,
                        mid,
                        dark,
                        mid,
                        light,
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: .25),
                        blurRadius: size * .1,
                        offset: Offset(0, size * .04),
                      ),
                    ],
                  ),
                ),
                _circle(
                  size * .085,
                  BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [dark, light],
                    ),
                  ),
                ),
                _circle(
                  size * .105,
                  BoxDecoration(shape: BoxShape.circle, color: p.accent),
                ),
                _circle(
                  size * .105,
                  BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.white.withValues(alpha: .34),
                        Colors.transparent,
                        Colors.black.withValues(alpha: .24),
                      ],
                    ),
                  ),
                ),
                _circle(
                  size * .16,
                  BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: light.withValues(alpha: .65),
                      width: max(1, size * .018),
                    ),
                  ),
                ),
                Center(
                  child: ShaderMask(
                    shaderCallback: (r) => LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.white, light],
                    ).createShader(r),
                    // 白色圖示底下墊一層偏移的淡黑，當作浮起來的陰影
                    child: Stack(
                      children: [
                        Transform.translate(
                          offset: Offset(0, size * .02),
                          child: widget.glyph(
                            Colors.black.withValues(alpha: .35),
                            size * .36,
                          ),
                        ),
                        widget.glyph(Colors.white, size * .36),
                      ],
                    ),
                  ),
                ),
                // 上方一道柔和的反光
                Positioned(
                  left: size * .17,
                  right: size * .17,
                  top: size * .1,
                  height: size * .36,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.all(
                        Radius.elliptical(size * .33, size * .18),
                      ),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.white.withValues(alpha: .42),
                          Colors.white.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            )
          : Stack(
              children: [
                _circle(
                  0,
                  BoxDecoration(
                    shape: BoxShape.circle,
                    color: p.sec.withValues(alpha: .12),
                  ),
                ),
                _circle(
                  size * .1,
                  BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: p.sec.withValues(alpha: .3),
                      width: 1.5,
                    ),
                  ),
                ),
                Center(
                  child: widget.glyph(
                    p.sec.withValues(alpha: .55),
                    size * .36,
                  ),
                ),
              ],
            ),
    );
    if (!earned) return coin;
    return GestureDetector(
      onTap: () => _spin.forward(from: 0),
      child: AnimatedBuilder(
        animation: _spin,
        builder: (context, child) => Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, .002)
            ..rotateY(Curves.easeOutBack.transform(_spin.value) * 2 * pi),
          child: child,
        ),
        child: coin,
      ),
    );
  }
}

class BadgeMedal extends StatelessWidget {
  const BadgeMedal({
    super.key,
    required this.kind,
    required this.value,
    this.size = 64,
  });
  final BadgeKind kind;
  final int value;
  final double size;

  static final _icons = <String, Widget Function(Color, double)>{
    'streak': MedalCoin.flame,
    'imported': MedalCoin.material(Icons.download_rounded),
    'learned': MedalCoin.material(Icons.menu_book_rounded),
    'mastered': MedalCoin.material(Icons.verified_rounded),
  };

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final tier = kind.earned(value), earned = tier > 0;
    return Semantics(
      label:
          '${kind.title}，${earned ? '第 $tier 級（共 ${kind.tiers.length} 級）' : '還沒達成'}，$value / ${kind.next(value)}',
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: size,
              height: size,
              child: MedalCoin(tier: tier, glyph: _icons[kind.id]!, size: size),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < kind.tiers.length; i++)
                  Container(
                    width: 8,
                    height: 3,
                    margin: const EdgeInsets.symmetric(horizontal: 1.5),
                    decoration: ShapeDecoration(color: i < tier
                          ? MedalCoin.metal(i + 1).$2
                          : p.sec.withValues(alpha: .25), shape: SquircleBorder(radius: 2, side: BorderSide.none)),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              kind.title,
              style: ts(F.cap2, w: w6, c: p.sec),
            ),
            const SizedBox(height: 2),
            Text('$value / ${kind.next(value)}', style: ts(F.cap, w: w7)),
          ],
        ),
      ),
    );
  }
}

/// 選主題色：紙張顏色的小方塊，下面一條主色寫著名字；名字用紙張色，深色模式也看得清楚
class ThemeGrid extends StatelessWidget {
  const ThemeGrid({super.key, required this.selection, required this.onSelect});
  final String selection;
  final ValueChanged<String> onSelect;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return LayoutBuilder(
      builder: (context, c) {
        final w = (c.maxWidth - 20) / 3;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final t in AppTheme.all)
              Tap(
                label: t.name,
                onTap: () => onSelect(t.id),
                child: Container(
                  width: w,
                  height: 76,
                  clipBehavior: Clip.antiAlias,
                  foregroundDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(Radii.md),
                    border: selection == t.id
                        ? Border.all(color: p.ink, width: 2)
                        : null,
                  ),
                  decoration: inkDecoration(p, fill: Color.alphaBlend(t.swatch, p.card), radius: Radii.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                          child: Text(
                            'Aa',
                            style: ts(F.title3, w: w7, c: t.base),
                          ),
                        ),
                      ),
                      Container(
                        height: 28,
                        color: t.base,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                t.name,
                                maxLines: 1,
                                style: ts(F.cap, w: w7, c: t.swatch),
                              ),
                            ),
                            if (selection == t.id)
                              Icon(
                                Icons.check_rounded,
                                size: 14,
                                color: t.swatch,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// 兩欄（或多欄）等寬格子
class StackGrid extends StatelessWidget {
  const StackGrid({
    super.key,
    required this.children,
    this.columns = 2,
    this.spacing = 10,
  });
  final List<Widget> children;
  final int columns;
  final double spacing;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final w = (c.maxWidth - spacing * (columns - 1)) / columns;
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [
          for (final child in children) SizedBox(width: w, child: child),
        ],
      );
    },
  );
}

/// 自動縮小才放得下的單行大字（iOS 的 minimumScaleFactor）
class FitText extends StatelessWidget {
  const FitText(
    this.text, {
    super.key,
    required this.style,
    this.alignment = Alignment.centerLeft,
  });
  final String text;
  final TextStyle style;
  final Alignment alignment;
  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: alignment,
    child: Text(text, maxLines: 1, style: style),
  );
}

/// 新題目出現時，題目和選項一個接一個往上滑進來
class StaggerIn extends StatefulWidget {
  const StaggerIn({super.key, required this.index, required this.child});
  final int index;
  final Widget child;
  @override
  State<StaggerIn> createState() => _StaggerInState();
}

class _StaggerInState extends State<StaggerIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 400 + 50 * widget.index),
  )..forward();
  late final Animation<double> _a = CurvedAnimation(
    parent: _c,
    curve: Interval(
      50 * widget.index / (400 + 50 * widget.index),
      1,
      curve: Curves.easeOutCubic,
    ),
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: _a,
      builder: (_, child) => Opacity(
        opacity: _a.value,
        child: Transform.translate(
          offset: Offset(0, still ? 0 : 18 * (1 - _a.value)),
          child: child,
        ),
      ),
      child: widget.child,
    );
  }
}
