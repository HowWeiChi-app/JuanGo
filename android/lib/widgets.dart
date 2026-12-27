// 共用元件。Android 沒有 iOS 的清單、選單與導覽列，這裡做出相同排版的版本，
// 各畫面就能用和 SwiftUI 差不多的結構來寫。

import 'dart:math';
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'services.dart';
import 'settings.dart';
import 'store.dart';
import 'ink.dart';
import 'theme.dart';
import 'tour.dart';
import 'squircle.dart';
import 'sf_icons.dart';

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
    this.child = const SizedBox.shrink(),
    this.card,
    this.onTap,
    this.onDoubleTap,
    this.onLongPress,
    this.dim = true,
    this.label,
  });
  final Widget child;

  /// 標籤本身是墨線卡片時用這個代替 child：按下時整張往陰影方向下沉，
  /// 卡片要把拿到的位移交給 inkDecoration(shift:)，陰影才會跟著收起（和 iOS 的 .pressCard 一樣）
  final Widget Function(Offset shift)? card;
  final VoidCallback? onTap, onDoubleTap, onLongPress;
  final bool dim;

  final String? label;
  @override
  State<Tap> createState() => _TapState();
}

class _TapState extends State<Tap> {
  bool _down = false;
  DateTime _since = DateTime.fromMillisecondsSinceEpoch(0);
  // 和 iOS 的 OutlinedPressBox 一樣：按下後至少停留 0.14 秒
  void _set(bool v) {
    if (!mounted) return;
    if (v) {
      _since = DateTime.now();
      if (!_down) setState(() => _down = true);
      return;
    }
    final left =
        const Duration(milliseconds: 140) - DateTime.now().difference(_since);
    if (left.isNegative) {
      if (_down) setState(() => _down = false);
    } else {
      Future.delayed(left, () {
        if (mounted && _down) setState(() => _down = false);
      });
    }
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
        // 確定是點擊才輕震：在按下時震的話，從這一列開始捲動也會震
        onTapUp: enabled
            ? (_) {
                Feedback2.light();
                _set(false);
              }
            : null,
        onTapCancel: enabled ? () => _set(false) : null,
        onTap: widget.onTap,
        onDoubleTap: widget.onDoubleTap,
        onLongPress: widget.onLongPress,
        child: AnimatedOpacity(
          // 和 iOS 的 OutlinedPressBox、InkPress 一樣：按下 .72、放開回 1；停用 .4
          // iOS 的 .snappy(0.12)：按下與放開同速
          duration: const Duration(milliseconds: 120),
          // 在 OwnBar 裡面時由整條膠囊負責淡化，這裡不再淡一次
          opacity: !enabled && widget.dim
              ? .4
              : (_down && !_InOwnBar.inside(context) ? .72 : 1),
          child: TweenAnimationBuilder<Offset>(
            // 下沉用絕對位移（和 InkDecor 一樣），不是子元件大小的比例
            tween: Tween(
              end: widget.card != null && _down ? inkShift : Offset.zero,
            ),
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            builder: (_, o, child) =>
                Transform.translate(offset: o, child: child),
            child:
                widget.card?.call(_down ? Offset.zero : inkShift) ??
                widget.child,
          ),
        ),
      ),
    );
  }
}

/// 標記「這個元件在 OwnBar 裡」：OwnBar 的淡化由整條膠囊負責，裡面的 Tap 不再各自淡化
class _InOwnBar extends InheritedWidget {
  const _InOwnBar({
    required this.pill,
    required this.hide,
    required super.child,
  });

  /// 選單從這條膠囊展開時先藏起膠囊，不然它的框線會從選單的圓角後面露出來
  final ValueChanged<bool> hide;

  /// 整條膠囊的 key：裡面的選單要從整條膠囊長出來，不是從單顆圓
  final GlobalKey pill;

  static _InOwnBar? _of(BuildContext c) =>
      c.getElementForInheritedWidgetOfExactType<_InOwnBar>()?.widget
          as _InOwnBar?;
  static bool inside(BuildContext c) => _of(c) != null;

  @override
  bool updateShouldNotify(_InOwnBar old) => false;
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
    this.radius,
  });
  final String? label, semantic;

  /// 圓角；沒給就是膠囊（高的一半）。提示框按鈕用「外框圓角－內距」，和外框同心
  final double? radius;
  final IconData? icon;
  final Widget? child;
  final Color? fill, fg;
  final double height;
  final double? width;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    // 沒有填色的按鈕，字和圖示一律主題色
    final color = fg ?? p.accent;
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
      radius: radius ?? (height > 56 ? Radii.section : height / 2),
      child: Container(
        height: height,
        width: width,
        alignment: Alignment.center,
        // iOS PillButtonStyle：水平內距 12（最少高 44）
        padding: const EdgeInsets.symmetric(horizontal: 12),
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
    this.radius = Radii.lg,
  });
  final bool selected;
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final fg = selected ? p.onAccent : p.ink;
    return InkPress(
      onTap: onTap,
      fill: selected ? p.accent : p.card,
      radius: radius,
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
    this.size = 44, // iOS 頁首圓鈕的大小
    this.color,
    this.fill,
    this.radius,
    this.dimWhenOff = true,
  });
  final IconData icon;
  final VoidCallback? onTap;
  final bool dimWhenOff;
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
      dimWhenOff: dimWhenOff,
      radius: radius ?? size / 2,
      child: SizedBox(
        width: size,
        height: size,
        // 按鈕的圖示一律主題色
        child: Icon(icon, size: size * .52, color: color ?? p.accent),
      ),
    );
  }
}

/// ownbar：每個圖示各自是一顆直徑 d 的圓，圓與圓相切，外框合成同一個膠囊（墨線、硬陰影）。
/// 膠囊的寬 = 圓數 × d，高 = d；陰影的位移留在盒子外面（和 InkPress 一樣讓出 inkLine／inkShiftY）。
/// 按下（任一顆）時整條往陰影方向沉、陰影收起、透明度 .72，放開後回彈，和 iOS 的 InkPress 一致。
class OwnBar extends StatefulWidget {
  const OwnBar({
    super.key,
    required this.children,
    this.d = 44,
    this.fill,
    this.w,
  });

  /// 每一項都是一顆圓裡的按鈕（OwnBarIcon 或 Tap(dim: false) + Center(Icon)），會被放進 d×d 的格子
  final List<Widget> children;
  final double d;
  final Color? fill;

  /// 只有一項時可以指定寬度，畫成長膠囊（例如「為你精選」字庫選單），高度仍是 d
  final double? w;

  @override
  State<OwnBar> createState() => _OwnBarState();
}

class _OwnBarState extends State<OwnBar> {
  bool _down = false;
  bool _hidden = false;
  final _pill = GlobalKey();
  void _hide(bool v) {
    if (mounted && _hidden != v) setState(() => _hidden = v);
  }

  DateTime _since = DateTime.fromMillisecondsSinceEpoch(0);
  // 和 iOS 的 OutlinedPressBox 一樣：按下後至少停留 0.14 秒，輕點也看得到回饋
  void _set(bool v) {
    if (!mounted) return;
    if (v) {
      _since = DateTime.now();
      if (!_down) setState(() => _down = true);
      return;
    }
    final left =
        const Duration(milliseconds: 140) - DateTime.now().difference(_since);
    if (left.isNegative) {
      if (_down) setState(() => _down = false);
    } else {
      Future.delayed(left, () {
        if (mounted && _down) setState(() => _down = false);
      });
    }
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
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          builder: (_, o, child) => Opacity(
            opacity: _hidden ? 0 : 1,
            child: Transform.translate(offset: o, child: child),
          ),
          // DecoratedBox 不內縮子元件（Container 會把邊線 1.5 當 padding，圓就會被擠出溢出）。
          // 淡化只套在圖示列上，底色與墨線維持不透明（和 iOS 的 OutlinedPressBox 一樣）
          child: DecoratedBox(
            key: _pill,
            decoration: ShapeDecoration(
              color: widget.fill ?? p.card,
              shape: inkShape(d / 2, outline: p.inkOutline),
              shadows: _down
                  ? const []
                  : [
                      BoxShadow(
                        color: p.inkShadow,
                        offset: inkShift,
                        blurRadius: 0,
                      ),
                    ],
            ),
            child: SizedBox(
              width: widget.w ?? d * widget.children.length,
              height: d,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 120),
                opacity: _down ? .72 : 1,
                child: _InOwnBar(
                  pill: _pill,
                  hide: _hide,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final c in widget.children)
                        SizedBox(width: widget.w ?? d, height: d, child: c),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// ownbar 膠囊裡的一顆圖示（照 iOS 的 OwnBarButton）：圖示置中，按下時由整條膠囊一起回饋
class OwnBarIcon extends StatelessWidget {
  const OwnBarIcon({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
    this.color,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;
  @override
  Widget build(BuildContext context) => Tap(
    dim: false,
    label: label,
    onTap: onTap,
    child: Center(
      // iOS：右上膠囊裡的圖示都是主題色
      child: Icon(icon, size: 22, color: color ?? Palette.of(context).accent),
    ),
  );
}

/// 導覽列右上角的圖示按鈕
class BarIcon extends StatelessWidget {
  const BarIcon({
    super.key,
    required this.icon,
    this.onTap,
    this.label,
    this.color,
  });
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
                  padding: const EdgeInsets.fromLTRB(pageX, 0, pageX, 16),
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
    this.large = false,
    this.done = false,
    this.controller,
  });
  final String? title;
  final Widget? titleWidget;
  final List<Widget> slivers;
  final List<Widget> actions;
  final bool close;
  final Widget? leading, search, bottom;
  // 捲動超過一小段後，導覽列才浮出標題（付費頁等有大標題的頁面用）
  final bool scrollTitle;

  /// iOS 的大標題（沒寫 `.inline` 的頁面都是）：標題在內容最上面，捲走後才在導覽列淡入
  final bool large;

  /// iOS 的「完成」：右上角打勾關閉，左邊沒有按鈕
  final bool done;
  // 可選：外面傳入的捲動控制器（例如開頁後要捲到底，iOS defaultScrollAnchor(.bottom)）；不傳就用內部的
  final ScrollController? controller;

  @override
  State<NavPage> createState() => _NavPageState();
}

class _NavPageState extends State<NavPage> {
  late final ScrollController _scroll = widget.controller ?? ScrollController();
  bool _scrolled = false;

  @override
  void initState() {
    super.initState();
    if (_fades) _scroll.addListener(_onScroll);
  }

  bool get _fades => widget.scrollTitle || widget.large;

  void _onScroll() {
    if (!mounted) return;
    final v = _scroll.hasClients && _scroll.offset > (widget.large ? 36 : 90);
    if (v != _scrolled) setState(() => _scrolled = v);
  }

  @override
  void dispose() {
    if (_fades) _scroll.removeListener(_onScroll);
    // 外面傳進來的控制器由外面釋放
    if (widget.controller == null) _scroll.dispose();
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
                    child: _fades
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
                        // 兩行的標題（課文名稱＋這頁在看什麼）在字放大時縮回頁首的高度
                        : widget.titleWidget != null
                        ? FittedBox(
                            fit: BoxFit.scaleDown,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth:
                                    MediaQuery.sizeOf(context).width - 150,
                              ),
                              child: widget.titleWidget,
                            ),
                          )
                        : Text(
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
                        (canPop && !widget.done
                            ? CircleBtn(
                                icon: widget.close
                                    ? SFIcons.xmark
                                    : SFIcons.chevronLeft,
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
                        if (widget.done)
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: CircleBtn(
                              icon: SFIcons.checkmark,
                              label: '完成',
                              size: 44,
                              color: Palette.of(context).accent,
                              onTap: () => Navigator.of(context).maybePop(),
                            ),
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
                  if (widget.large)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                        child: Text(
                          widget.title ?? '',
                          style: ts(F.largeTitle, w: w7),
                        ),
                      ),
                    ),
                  if (widget.search != null)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(pageX, 4, pageX, 14),
                        child: widget.search,
                      ),
                    ),
                  // 小標題頁：第一個區塊離頁首圓鈕約 28（iOS 內容上方的 padding）
                  if (!widget.large &&
                      widget.search == null &&
                      widget.slivers.firstOrNull is Sec)
                    const SliverToBoxAdapter(child: SizedBox(height: 14)),
                  ...widget.slivers,
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: widget.bottom != null
                          ? 12
                          : BottomInset.of(context),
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

/// 推到整個 App 上面、蓋住分頁列：書本和裡面的每一頁都這樣開
Future<T?> pushOverTabs<T>(BuildContext c, Widget page) =>
    Navigator.of(c, rootNavigator: true).push<T>(
      slideRoute(
        Builder(
          builder: (c) => Material(color: Palette.of(c).bg, child: page),
        ),
      ),
    );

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

/// 底部頁面。height 沒給就是接近全螢幕；expandable 是 iOS 的兩段高度（.medium／指定高度 ↔ .large），
/// 頂端有小橫條，往上拉開、往下拉回或關閉（沒給 height 就是半個螢幕）
Future<T?> presentSheet<T>(
  BuildContext c,
  Widget Function(BuildContext) builder, {
  double? height,
  bool expandable = false,
}) {
  final media = MediaQuery.of(c);
  // 狀態列高度：sheet 的內容要從狀態列下面開始（頁首的圓鈕不能跑到狀態列底下）。
  // 從另一個 sheet 再開的 sheet，media 的 top 已經被上一層清成 0，所以直接讀 View 的系統內距
  final view = View.of(c);
  final topInset = max(
    media.padding.top,
    view.padding.top / view.devicePixelRatio,
  );
  return showModalBottomSheet<T>(
    context: c,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Palette.of(c).bg,
    clipBehavior: Clip.antiAlias,
    constraints: const BoxConstraints(maxWidth: 640),
    // 頂部是超圓角（iOS 26 系統 sheet 的大圓角約 38～39，比卡片的 26 大），底下直的
    shape: const SquircleBorder(radius: 38, topOnly: true),
    builder: (ctx) {
      final keyboard = MediaQuery.viewInsetsOf(ctx).bottom;
      final full = media.size.height - topInset - 12;
      final rest = height == null
          ? (expandable ? media.size.height / 2 : full)
          : height + media.padding.bottom + topInset;
      return Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: _SheetFrame(
          rest: min(rest, full - keyboard),
          full: full - keyboard,
          expandable: expandable,
          // 狀態列的高度用內距讓開（頁首從這裡往下排），MediaQuery 的 top 清成 0，NavPage 等頁面的 barTop 才照舊
          // 上面留的狀態列空間也要鋪紙紋，不然會和底下的紙紋差一截
          // sheet 上緣已經在狀態列下面（見上面的 height／full），內容不再加一次頂部內距，
          // 頁首的圓鈕離上緣 16、離右緣 16，才會等距
          child: PaperBackground(
            child: MediaQuery.removePadding(
              context: ctx,
              removeTop: true,
              child: builder(ctx),
            ),
          ),
        ),
      );
    },
  );
}

/// presentSheet 的高度：固定，或兩段（頂端小橫條可以拖）
class _SheetFrame extends StatefulWidget {
  const _SheetFrame({
    required this.rest,
    required this.full,
    required this.expandable,
    required this.child,
  });
  final double rest, full;
  final bool expandable;
  final Widget child;

  @override
  State<_SheetFrame> createState() => _SheetFrameState();
}

class _SheetFrameState extends State<_SheetFrame> {
  bool _large = false;
  double? _drag; // 手指拖著時的高度

  void _end(double velocity) {
    final h = _drag ?? widget.rest;
    if (velocity > 700 && !_large || h < widget.rest * .7) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _large = velocity.abs() > 700
          ? velocity < 0
          : h > (widget.rest + widget.full) / 2;
      _drag = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.expandable) {
      return SizedBox(height: widget.rest, child: widget.child);
    }
    final settled = _large ? widget.full : widget.rest;
    return AnimatedContainer(
      duration: Duration(milliseconds: _drag == null ? 280 : 0),
      curve: Curves.easeOutCubic,
      height: _drag ?? settled,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          Align(
            alignment: Alignment.topCenter,
            child: Semantics(
              button: true,
              label: _large ? '縮小' : '展開',
              onTap: () => setState(() => _large = !_large),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onVerticalDragStart: (_) => setState(() => _drag = settled),
                onVerticalDragUpdate: (d) => setState(
                  () => _drag = ((_drag ?? settled) - d.delta.dy).clamp(
                    0.0,
                    widget.full,
                  ),
                ),
                onVerticalDragEnd: (d) => _end(d.primaryVelocity ?? 0),
                onVerticalDragCancel: () => setState(() => _drag = null),
                child: SizedBox(
                  width: 140,
                  height: 22,
                  child: Align(
                    alignment: const Alignment(0, -.5),
                    child: Container(
                      width: 36,
                      height: 5,
                      decoration: BoxDecoration(
                        color: Palette.of(context).ter,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// MARK: 分組清單（iOS 的 insetGrouped）

/// 一個分組：可以直接給 children，或給 count + builder（幾千筆的字庫用這個才不會卡）
/// 1234 → 1,234（iOS 的 Text 會自動加千分位）
String grouped(int n) =>
    '$n'.replaceAllMapped(RegExp(r'(?<=\d)(?=(\d{3})+$)'), (_) => ',');

/// 頁面內容的左右邊距、區塊之間的距離（iOS：.padding(.horizontal, 18)、VStack(spacing: 20)）
const pageX = 18.0, sectionGap = 20.0;

/// 列的文字從卡片內距往右多少開始（圖示寬＋間距）；分隔線從這裡畫起
abstract interface class RowInset {
  double get rowInset;
}

double _insetOf(Widget w) => switch (w) {
  RowInset(:final rowInset) => rowInset,
  SwipeRow(:final child) => _insetOf(child),
  Opacity(:final child?) => _insetOf(child),
  Tap(:final child) => _insetOf(child),
  _ => 0,
};

class Sec extends StatelessWidget {
  const Sec({
    super.key,
    this.header,
    this.footer,
    this.children,
    this.count,
    this.builder,
    this.headerWidget,
    this.tour,
  });
  final String? header, footer;

  /// 新手導覽介紹到的卡片（tour.dart）
  final String? tour;
  final Widget? headerWidget;
  final List<Widget>? children;
  final int? count;
  final Widget Function(BuildContext, int)? builder;

  Widget _spot(Widget card) => switch (tour) {
    final id? => TourSpot(id, child: card),
    null => card,
  };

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
              padding: const EdgeInsets.fromLTRB(pageX + 16, 0, pageX + 16, 6),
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
            padding: const EdgeInsets.symmetric(horizontal: pageX),
            sliver: SliverToBoxAdapter(
              child: _spot(
                InkBox(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < n; i++) ...[
                        list[i],
                        if (i < n - 1)
                          Padding(
                            padding: EdgeInsets.only(
                              left: 16 + _insetOf(list[i + 1]),
                              right: 16,
                            ),
                            child: Container(height: .5, color: p.separator),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          )
        else
          // 幾千筆的字庫：整組共用一張墨線卡片（iOS 的 SectionBox 包 LazyVStack），列只建出看得到的部分
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: pageX),
            sliver: DecoratedSliver(
              decoration: ShapeDecoration(
                color: p.card,
                shadows: [
                  BoxShadow(
                    color: p.inkShadow,
                    offset: inkShift,
                    blurRadius: 0,
                  ),
                ],
                shape: SquircleBorder(
                  radius: Radii.section,
                  side: BorderSide(color: p.inkOutline, width: inkLine),
                ),
              ),
              sliver: SliverPadding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                sliver: SliverList.separated(
                  itemCount: n,
                  itemBuilder: builder!,
                  separatorBuilder: (_, _) => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Container(height: .5, color: p.separator),
                  ),
                ),
              ),
            ),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              pageX + 16,
              footer != null ? 6 : 0,
              pageX + 16,
              sectionGap,
            ),
            child: footer != null
                ? Text(footer!, style: ts(F.foot, c: p.sec))
                : null,
          ),
        ),
      ],
    );
  }
}

/// 系統字級放大的倍數（最多 1.3，main.dart 設的上限）：高度寫死的地方乘上它，字才不會超出去
double textGrow(BuildContext context) =>
    max(1, MediaQuery.textScalerOf(context).scale(20) / 20);

/// 卡片裡只有一句說明的列（還沒有內容、讀取失敗）：一行時和 RowTile 一樣高
class NoteRow extends StatelessWidget {
  const NoteRow(this.text, {super.key, this.font = F.body});
  final String text;
  final double font;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        heightFactor: 1,
        child: Text(text, style: ts(font, c: Palette.of(context).sec)),
      ),
    ),
  );
}

/// 清單的一列：左圖示、標題＋副標、右側內容、箭頭
class RowTile extends StatelessWidget implements RowInset {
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
    this.leadingWidth = 24,
    this.subtitleLines = 1,
    this.subtitleStyle,
    this.valueMonospace = false,
  });
  final Widget? leading, titleWidget, trailing;
  final String? title, subtitle, value;
  final bool chevron;
  final VoidCallback? onTap;
  final Color? titleColor;
  final TextStyle? titleStyle;
  final double leadingWidth;
  final int subtitleLines;
  final TextStyle? subtitleStyle;
  // value 用等寬字（使用者 ID、共享清單代碼，iOS 是 .monospaced()）
  final bool valueMonospace;
  @override
  double get rowInset => leading == null ? 0 : leadingWidth + 14;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
                        // iOS 設定列的副標題：footnote 半粗
                        style: subtitleStyle ?? ts(F.foot, w: w6, c: p.sec),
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
                  style: ts(F.body, c: p.sec, mono: valueMonospace),
                ),
              ),
            ],
            if (trailing != null) ...[const SizedBox(width: 10), trailing!],
            if (chevron) ...[
              const SizedBox(width: 8),
              Icon(SFIcons.chevronRight, size: 17, color: p.ter),
            ],
          ],
        ),
      ),
    );
    return onTap == null ? row : Tap(onTap: onTap, dim: false, child: row);
  }
}

class SwitchRow extends StatelessWidget implements RowInset {
  const SwitchRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.icon,
  });
  final String title;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final IconData? icon;
  @override
  double get rowInset => icon == null ? 0 : 38;
  @override
  Widget build(BuildContext context) => RowTile(
    title: title,
    leading: icon == null
        ? null
        : Icon(icon, size: 21, color: Palette.of(context).accent),
    // 照 iOS：開關不撐高列高（預設 48 點擊區會把列撐到 70）
    trailing: Switch(
      value: value,
      onChanged: onChanged,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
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
                              card: (shift) => Container(
                                margin: const EdgeInsets.all(4),
                                decoration: inkDecoration(
                                  Palette.of(context),
                                  shift: shift,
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

/// 搜尋框和旁邊圓鈕的高度，和 iOS 的 SearchRow 一樣
const double searchHeight = 48;

/// 搜尋框（對應 iOS 的 SearchRow）：墨線膠囊（高 48、圓角 24），有焦點或有字時右邊出現 48 的圓鈕，
/// 是「關閉搜尋」（清空並收起鍵盤）；有 accessory 時未搜尋也顯示那顆圓鈕。框裡不放清除鈕，只有右邊那一顆。
class SearchBox extends StatefulWidget {
  const SearchBox({
    super.key,
    required this.controller,
    required this.hint,
    this.onChanged,
    this.onSubmit,
    this.focus,
    this.accessory,
  });
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged, onSubmit;
  final FocusNode? focus;

  /// 未搜尋時右邊常駐的圓鈕（iOS 的 SearchAccessory）；沒給就只在搜尋時出現關閉鈕
  final Widget? accessory;

  @override
  State<SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<SearchBox> {
  FocusNode? _own;
  FocusNode get _node => widget.focus ?? (_own ??= FocusNode());

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  void _clearText() {
    widget.controller.clear();
    widget.onChanged?.call('');
  }

  /// iOS 的關閉搜尋：清空、收起鍵盤
  void _close() {
    _clearText();
    _node.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([widget.controller, _node]),
      builder: (context, _) {
        final hasText = widget.controller.text.isNotEmpty;
        // 有焦點或有字就是搜尋中（iOS 的 isActive）
        final active = _node.hasFocus || hasText;
        return Row(
          children: [
            Expanded(
              child: InkBox(
                radius: searchHeight / 2,
                child: Container(
                  height: searchHeight,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Icon(SFIcons.search, size: 19, color: p.sec),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: widget.controller,
                          focusNode: _node,
                          onChanged: widget.onChanged,
                          onSubmitted: widget.onSubmit,
                          textInputAction: TextInputAction.search,
                          autocorrect: false,
                          enableSuggestions: false,
                          style: ts(F.body, c: p.ink),
                          decoration: InputDecoration(
                            isCollapsed: true,
                            border: InputBorder.none,
                            hintText: widget.hint,
                            hintStyle: ts(F.body, c: p.hint),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // 圓鈕出現與換成關閉鈕：縮放 .72 加淡入，和 iOS 的 .transition(.scale(0.72).combined(with: .opacity)) 一樣
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: ScaleTransition(
                  scale: Tween(begin: .72, end: 1.0).animate(a),
                  child: child,
                ),
              ),
              child: active || widget.accessory != null
                  ? Padding(
                      key: ValueKey(active),
                      padding: const EdgeInsets.only(left: 10),
                      child: active
                          ? CircleBtn(
                              icon: SFIcons.xmark,
                              size: searchHeight,
                              label: '關閉搜尋',
                              onTap: _close,
                            )
                          : widget.accessory,
                    )
                  : const SizedBox.shrink(key: ValueKey('none')),
            ),
          ],
        );
      },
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
    final selected = max(
      0,
      widget.items.indexWhere((e) => e.$1 == widget.value),
    );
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
          int indexAt(double x) =>
              ((x - _pad) / slotW).floor().clamp(0, count - 1);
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
                onTapUp: (d) => widget.onChanged(
                  widget.items[indexAt(d.localPosition.dx)].$1,
                ),
                onHorizontalDragStart: (d) => setState(() {
                  _pressing = true;
                  _dragX = d.localPosition.dx.clamp(minX, maxX).toDouble();
                }),
                onHorizontalDragUpdate: (d) => setState(
                  () =>
                      _dragX = d.localPosition.dx.clamp(minX, maxX).toDouble(),
                ),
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
                    color: p.card,
                    shape: StadiumBorder(
                      side: BorderSide(color: p.inkOutline, width: inkLine),
                    ),
                    shadows: [
                      BoxShadow(
                        color: p.inkShadow,
                        offset: inkShift,
                        blurRadius: 0,
                      ),
                    ],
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
                            color: p.accent.withValues(
                              alpha: _pressing ? .8 : .94,
                            ),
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
  Path getClip(Size size) => const StadiumBorder().getOuterPath(
    Rect.fromLTWH(left, inset, width, size.height - inset * 2),
  );
  @override
  bool shouldReclip(_PillClipper old) =>
      old.left != left || old.width != width || old.inset != inset;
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
        child: Illus(name, size: size, color: filled ? p.onAccent : accent),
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
  if (icon == SFIcons.search || icon == SFIcons.lineHorizontal3DecreaseCircle) {
    return 'IllusSearch';
  }
  if (icon == SFIcons.clock) return 'IllusClock';
  if (icon == SFIcons.checkmarkCircle) return 'IllusCelebrate';
  if (icon == SFIcons.booksVertical ||
      icon == SFIcons.bookClosedFill ||
      icon == SFIcons.tray ||
      icon == SFIcons.docViewfinder) {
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
    this.more = false,
    this.onTap,
  }) : child = null,
       extent = 44;

  /// 選單裡放一整列自訂的內容（例如等級的分段選擇、開關），高度固定。操作後由選單自己重畫
  const MenuEntry.custom({required this.child, this.extent = 44})
    : title = '',
      subtitle = null,
      icon = null,
      checked = false,
      destructive = false,
      header = false,
      keepOpen = true,
      more = false,
      onTap = null;

  final Widget Function(VoidCallback refresh)? child;
  final double extent;
  final String title;
  final String? subtitle;
  final IconData? icon;
  final bool checked, destructive;

  /// 分組標題（iOS 選單的 Section），不能點
  final bool header;

  /// 點了不關選單（iOS 的 closes: false，例如篩選）
  final bool keepOpen;

  /// 點了會進到下一層（資料夾），右邊有箭頭
  final bool more;
  final VoidCallback? onTap;
}

/// 選單底色跟著主題（和 App 的卡片同色），不用系統灰
Color menuSurface(Palette p) => p.card;

/// 從按鈕本身展開選單。context 要是按鈕自己的
/// 按鈕原地長成選單卡片，平順停住、不回彈（使用者選的，和 iOS 的彈跳動畫刻意不同）
/// [expand]：false 時改從按鈕下方長出來，按鈕保持可見（新增頁的收件匣）
/// [centered]：面板的中線對著按鈕的中線（iOS 的 AppPopMenu(centered:)）
Future<void> showAppMenu(
  BuildContext context,
  List<MenuEntry> entries, {
  bool centered = false,
  bool expand = true,
  double width = 260,
  List<MenuEntry> Function()? live,
  ValueChanged<bool>? hideButton,
}) async {
  final p = Palette.of(context);
  // 在 OwnBar 膠囊裡的按鈕：選單從整條膠囊長出來，不是從單顆圓
  final bar = _InOwnBar._of(context);
  final box =
      (bar?.pill.currentContext ?? context).findRenderObject() as RenderBox;
  final overlay =
      Navigator.of(
            context,
            rootNavigator: true,
          ).overlay!.context.findRenderObject()
          as RenderBox;
  final rect = box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
  final anchor = expand
      ? rect
      : Rect.fromLTWH(rect.left, rect.bottom + 6, rect.width, 0);
  // 展開時藏起按鈕，收回到底才顯示
  final hide = expand ? bar?.hide ?? hideButton : null;
  hide?.call(true);
  final i = await showGeneralDialog<int>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: '關閉選單',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 240),
    transitionBuilder: (_, _, _, child) => child,
    pageBuilder: (ctx, animation, _) => _ExpandingMenu(
      animation: animation,
      anchor: anchor,
      entries: live ?? () => entries,
      p: p,
      centered: centered,
      width: width,
      onClosed: () => hide?.call(false),
    ),
  );
  if (i != null) (live?.call() ?? entries)[i].onTap?.call();
}

class _ExpandingMenu extends StatefulWidget {
  const _ExpandingMenu({
    required this.animation,
    required this.anchor,
    required this.entries,
    required this.p,
    this.centered = false,
    this.width = 260,
    required this.onClosed,
  });
  final VoidCallback onClosed;
  final Animation<double> animation;
  final bool centered;
  final double width;
  final Rect anchor;

  /// 每次重畫都再問一次：點了不關的項目（篩選）勾選狀態才會跟著變
  final List<MenuEntry> Function() entries;
  final Palette p;
  @override
  State<_ExpandingMenu> createState() => _ExpandingMenuState();
}

class _ExpandingMenuState extends State<_ExpandingMenu> {
  double get _menuWidth => widget.width;
  // 平順展開、不回彈；收起時縮回按鈕
  late final CurvedAnimation _grow = CurvedAnimation(
    parent: widget.animation,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );

  void _status(AnimationStatus s) {
    if (s == AnimationStatus.dismissed) widget.onClosed();
  }

  @override
  void initState() {
    super.initState();
    widget.animation.addStatusListener(_status);
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_status);
    _grow.dispose();
    super.dispose();
  }

  /// 系統字級放大時，列高跟著放大
  double get _k => textGrow(context);

  double get _menuHeight {
    var h = 16.0;
    for (final e in widget.entries()) {
      h += e.header ? 30 * _k : e.extent * (e.child == null ? _k : 1);
    }
    return h;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final a = widget.anchor;
    final screen = MediaQuery.sizeOf(context);
    return AnimatedBuilder(
      animation: _grow,
      builder: (context, _) {
        final grow = _grow.value;
        // 按鈕在螢幕右半就靠右長出，否則靠左；下面放不下就往上長；都夾在安全區內
        final pad = MediaQuery.paddingOf(context);
        final safeTop = pad.top;
        final safeBottom = screen.height - pad.bottom;
        // 放不下就縮到可用的高度，裡面可以捲
        final full = _menuHeight;
        final mh = min(full, safeBottom - safeTop);
        final fx = widget.centered
            ? a.center.dx - _menuWidth / 2
            : a.center.dx > screen.width / 2
            ? a.right - _menuWidth
            : a.left;
        final fw = min(
          max(fx, 16.0),
          max(16.0, screen.width - 16 - _menuWidth),
        );
        final fy = min(
          max(a.top + mh <= safeBottom ? a.top : a.bottom - mh, safeTop),
          max(safeTop, safeBottom - mh),
        );
        // 位置、大小、圓角都從按鈕的矩形過渡到最後的面板；文字等面板長開了再淡入
        final radius = lerpDouble(min(a.width, a.height) / 2, 30, grow)!;
        final opacity = ((widget.animation.value - .45) / .55).clamp(0.0, 1.0);
        final side = widget.centered
            ? Alignment.topCenter
            : a.center.dx > screen.width / 2
            ? Alignment.topRight
            : Alignment.topLeft;
        // 包一層透明 Material：不然文字沒有 Material 祖先，會被 Flutter 標成黃色雙線
        return Material(
          type: MaterialType.transparency,
          child: Stack(
            children: [
              Positioned(
                left: lerpDouble(a.left, fw, grow)!,
                top: lerpDouble(a.top, fy, grow)!,
                width: lerpDouble(a.width, _menuWidth, grow)!,
                height: lerpDouble(a.height, mh, grow)!,
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: inkDecoration(
                    p,
                    fill: menuSurface(p),
                    radius: radius,
                  ),
                  // 內容一開始就照最後的大小排好，展開時不會換行或擠在一起
                  child: OverflowBox(
                    alignment: side,
                    minWidth: _menuWidth,
                    maxWidth: _menuWidth,
                    minHeight: mh,
                    maxHeight: mh,
                    child: Opacity(
                      opacity: opacity,
                      child: SingleChildScrollView(
                        physics: full > mh
                            ? const ClampingScrollPhysics()
                            : const NeverScrollableScrollPhysics(),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final (i, e) in widget.entries().indexed)
                                if (e.child case final build?)
                                  SizedBox(
                                    height: e.extent,
                                    child: Center(
                                      child: build(() => setState(() {})),
                                    ),
                                  )
                                else if (e.header)
                                  SizedBox(
                                    height: 30 * _k,
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Padding(
                                        padding: const EdgeInsets.only(
                                          left: 16,
                                        ),
                                        child: Text(
                                          e.title,
                                          // iOS 的 AppMenuHeader：footnote semibold、secondary
                                          style: ts(F.foot, w: w6, c: p.sec),
                                        ),
                                      ),
                                    ),
                                  )
                                else
                                  Tap(
                                    onTap: () {
                                      if (e.keepOpen) {
                                        e.onTap?.call();
                                        setState(() {});
                                      } else {
                                        Navigator.of(context).pop(i);
                                      }
                                    },
                                    child: SizedBox(
                                      height: 44 * _k,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                        ),
                                        child: Row(
                                          children: [
                                            // iOS 的 AppMenuRow：左邊 20 寬的圖示欄（有圖示就放圖示，否則勾選），文字在 10 之後
                                            SizedBox(
                                              width: 20,
                                              child: e.icon != null
                                                  ? Icon(
                                                      e.icon,
                                                      size: 18,
                                                      color: e.destructive
                                                          ? p.destructive
                                                          : p.ink,
                                                    )
                                                  : e.checked
                                                  ? Icon(
                                                      SFIcons.checkmark,
                                                      size: 18,
                                                      color: p.ink,
                                                    )
                                                  : null,
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  // 列高固定，長的（課文句子、清單名稱）收成一行
                                                  Text(
                                                    e.title,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: ts(
                                                      F.body,
                                                      c: e.destructive
                                                          ? p.destructive
                                                          : p.ink,
                                                    ),
                                                  ),
                                                  if (e.subtitle != null)
                                                    Text(
                                                      e.subtitle!,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: ts(
                                                        F.cap,
                                                        c: p.sec,
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                            if (e.more)
                                              Icon(
                                                SFIcons.chevronRight,
                                                size: 14,
                                                color: p.hint,
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 處理中：蓋住整頁不能點，中間一張小卡寫正在做什麼。放在 Stack 裡
class BusyOverlay extends StatelessWidget {
  const BusyOverlay(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: ColoredBox(
      color: Colors.black26,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 60),
          child: CardBox(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 12),
                Text(text, style: ts(F.body)),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// 點了會跳選單的元件
class MenuBtn extends StatefulWidget {
  const MenuBtn({
    super.key,
    required this.entries,
    this.child,
    this.button,
    this.label,
    this.centered = false,
    this.expand = true,
    this.width = 260,
  }) : assert(child != null || button != null);

  /// 選單對著按鈕置中
  final bool centered;

  /// 從按鈕原地展開（true）或在按鈕下方展開（false）
  final bool expand;
  final double width;

  final List<MenuEntry> Function() entries;

  /// 一般子元件：外面包 Tap（按下淡化＋下沉）
  final Widget? child;

  /// 圓鈕這類本身有按下效果的按鈕：把點擊交給它（和其他 InkPress 圓鈕完全一樣的回饋）
  final Widget Function(VoidCallback onTap)? button;
  final String? label;
  @override
  State<MenuBtn> createState() => _MenuBtnState();
}

class _MenuBtnState extends State<MenuBtn> {
  bool _hidden = false;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: _hidden ? 0 : 1,
    child: Builder(
      builder: (c) {
        void open() => showAppMenu(
          c,
          const [],
          live: widget.entries,
          centered: widget.centered,
          expand: widget.expand,
          width: widget.width,
          hideButton: (v) {
            if (mounted) setState(() => _hidden = v);
          },
        );
        if (widget.button != null) return widget.button!(open);
        return Tap(label: widget.label, onTap: open, child: widget.child!);
      },
    ),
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
  return showGeneralDialog<void>(
    context: c,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: '關閉',
    // iOS 的 AppAlertShade：黑色 30% 遮罩
    barrierColor: Colors.black.withValues(alpha: .3),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, _, _) =>
        _AlertBox(title: title, message: message, actions: actions),
    // 淡入時稍微放大到位，不回彈（使用者不要抄 iOS 的彈跳）；退場縮到 0.92、淡出
    transitionBuilder: (_, a, _, child) => AnimatedBuilder(
      animation: a,
      builder: (_, child) {
        final closing = a.status == AnimationStatus.reverse;
        final scale = lerpDouble(
          .92,
          1,
          (closing ? Curves.easeIn : Curves.easeOutCubic).transform(a.value),
        )!;
        return Opacity(
          opacity: a.value.clamp(0.0, 1.0),
          child: Transform.scale(scale: scale, child: child),
        );
      },
      child: child,
    ),
  );
}

/// 取消類的按鈕文字（iOS 是 role: .cancel）：排到最後，樣式是卡片色
const _cancelLabels = {'取消', '關閉', '稍後', '不要', '不用', '暫不', '先不要', '拒絕', '不同意'};

class _AlertBox extends StatelessWidget {
  const _AlertBox({required this.title, this.message, required this.actions});
  final String title;
  final String? message;
  final List<AlertAction> actions;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    bool isCancel(AlertAction a) =>
        !a.destructive && !a.bold && _cancelLabels.contains(a.label);
    // 取消類排到最後，和 iOS 的 alert 一樣
    final ordered = [
      for (final a in actions)
        if (!isCancel(a)) a,
      for (final a in actions)
        if (isCancel(a)) a,
    ];
    // 和 OwnBar 一樣是圓頭膠囊（按鈕 48 高，圓角 24）＋ 內距 14 ＝ 外框圓角 38（同心）
    const inner = 14.0;
    PillButton btn(AlertAction a) => PillButton(
      height: 48,
      label: a.label,
      fill: a.destructive || !a.bold ? null : p.accent,
      fg: a.destructive
          ? p.destructive
          : a.bold
          ? p.onAccent
          : p.accent,
      onTap: () {
        Navigator.of(context).pop();
        a.onTap?.call();
      },
    );
    // iOS 的 alert：固定寬 300（窄螢幕再縮），標題與說明靠左對齊
    final width = min(300.0, MediaQuery.sizeOf(context).width - 64);
    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      // 主題的 dialogTheme 會給 Dialog 畫一圈墨線外殼（半徑 26），和卡片本身的外框疊成兩條，這裡關掉，只留 InkBox
      shape: const RoundedRectangleBorder(side: BorderSide.none),
      insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: SizedBox(
        width: width,
        child: InkBox(
          radius: 24 + inner,
          padding: const EdgeInsets.all(inner),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // iOS：卡片上緣多 8（.padding(.top, 8)）、文字區再多 4，標題離上緣 26（含內距 14）
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        // iOS 的 .font(.app(.headline))：系統 headline 是 semibold
                        style: ts(F.headline, w: w6, c: p.ink),
                      ),
                      if (message != null) ...[
                        const SizedBox(height: 6),
                        Text(message!, style: ts(F.sub, c: p.sec)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                // iOS 的 AppAlertStack：按鈕一律整排直排、寬度相同，取消類排最後（不並排）
                for (final (i, a) in ordered.indexed) ...[
                  if (i > 0) const SizedBox(height: 8),
                  SizedBox(width: double.infinity, child: btn(a)),
                ],
              ],
            ),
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
        decoration: inkDecoration(
          p,
          fill: Color.alphaBlend(menuSurface(p), p.card),
          radius: Radii.section,
        ),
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
    // 和 iOS 的 appAlert（帶輸入框）一樣：墨線卡片、靠左的標題與說明、膠囊輸入框、按鈕直排全寬；
    // 取消排在最後（AppAlertStack 的規則）
    const inner = 14.0;
    final width = min(300.0, MediaQuery.sizeOf(context).width - 64);
    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(side: BorderSide.none),
      insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: SizedBox(
        width: width,
        child: InkBox(
          radius: 24 + inner,
          padding: const EdgeInsets.all(inner),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: ts(F.headline, w: w7, c: p.ink),
                    ),
                    if (widget.message != null) ...[
                      const SizedBox(height: 6),
                      Text(widget.message!, style: ts(F.sub, c: p.sec)),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // iOS 的 AppAlertField：膠囊、主色 8% 底、沒有外框
              Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                alignment: Alignment.centerLeft,
                decoration: ShapeDecoration(
                  color: p.ink.withValues(alpha: .08),
                  shape: const StadiumBorder(),
                ),
                child: TextField(
                  controller: _c,
                  autofocus: true,
                  onChanged: (_) => setState(() {}),
                  style: ts(F.body, c: p.ink),
                  decoration: InputDecoration(
                    hintText: widget.hint,
                    hintStyle: ts(F.body, c: p.hint),
                    isDense: true,
                    border: InputBorder.none,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              PillButton(
                label: widget.confirm,
                height: 48,
                fill: p.accent,
                fg: p.onAccent,
                // iOS 的確認鈕不會停用（沒有 .disabled），空白或格式不對時就不動作
                onTap: () {
                  if (!ok) return;
                  Navigator.of(context).pop();
                  widget.onDone(_c.text.trim());
                },
              ),
              const SizedBox(height: 8),
              PillButton(
                label: '取消',
                height: 48,
                onTap: () => Navigator.of(context).pop(),
              ),
            ],
          ),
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
      if (s < m.end && e > m.start && !gaps.any((g) => s < g.$2 && e > g.$1)) {
        keys.add(i);
      }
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
        SFIcons.speakerWave2Fill,
        size: size,
        color: Palette.of(context).accent,
      ),
    ),
  );
}

class DetailTag extends StatelessWidget {
  const DetailTag(
    this.text, {
    super.key,
    this.filled = false,
    this.radius = Radii.sm,
  });
  final String text;
  final bool filled;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: ShapeDecoration(
        // 半透明直接疊在頁面底色上（先混成卡片色的話，放在頁面上會看不見）
        color: filled ? p.accent : p.accent.withValues(alpha: .1),
        shape: SquircleBorder(radius: radius, side: BorderSide.none),
      ),
      child: Text(
        text,
        style: ts(F.cap, w: w7, c: filled ? p.onAccent : p.accent),
      ),
    );
  }
}

/// 字卡左上角的標籤（級數、詞性、考過的年份）。字級和高度都一樣，中文和英文字型的行高不同也對得齊
class CardTag extends StatelessWidget {
  const CardTag(
    this.text, {
    super.key,
    required this.color,
    required this.fill,
  });
  final String text;
  final Color color, fill;

  /// 探索字卡的內距。標籤的圓角＋內距＝卡片的圓角，角才會同心
  static const double cardPadding = 16;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: ShapeDecoration(
      color: fill,
      shape: const SquircleBorder(
        radius: Radii.section - cardPadding,
        side: BorderSide.none,
      ),
    ),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      strutStyle: const StrutStyle(
        fontSize: F.sub,
        height: 1.35,
        leadingDistribution: TextLeadingDistribution.even,
        forceStrutHeight: true,
      ),
      style: ts(F.sub, w: w7, c: color),
    ),
  );
}

/// 詞性（練習、探索）：淡色底配正文的顏色，每個主題、深淺色都看得清楚
class CardPosTag extends StatelessWidget {
  const CardPosTag(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return CardTag(text, color: p.ink, fill: p.accent.withValues(alpha: .18));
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
          decoration: ShapeDecoration(
            color: Color.alphaBlend(
              c.withValues(alpha: .06),
              Palette.of(context).card,
            ),
            shape: SquircleBorder(radius: Radii.md, side: BorderSide.none),
          ),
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
    this.outset = 0,
  });

  /// 往框外多畫多少
  final double outset;
  final Color track;

  /// (比例, 顏色)，從 12 點鐘方向接著畫
  final List<(double, Color)> parts;
  final double width;
  final bool round;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(width / 2 - outset);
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
              '首次即會',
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
                message: '答「會」晉升一階，答「不會」退回一階。\n初見 翻卡片 → 認得 英翻中 → 熟悉 中翻英 → 穩固 克漏字 → 精通 拼單字。\n達到精通並再次答對，即視為完全掌握。',
              ),
              child: Icon(SFIcons.questionCircle, size: 21, color: p.accent),
            ),
          ],
        ),
        const SizedBox(height: 12),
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
                      // 和 iOS 一樣只有底色，沒有墨線和陰影
                      decoration: ShapeDecoration(
                        color: i == 0
                            ? p.sec.withValues(alpha: .18)
                            : p.accent.withValues(alpha: .25 + i * .15),
                        shape: inkShape(Radii.sm),
                      ),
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
                // 底色、墨線、選中的外圈都用同一條超圓角路徑，邊才會平行（iOS 的 SwatchRing）
                child: CustomPaint(
                  painter: selection == t.id
                      ? _SwatchRing(t.accent(p.dark))
                      : null,
                  child: Container(
                    width: w - 6,
                    height: 76,
                    margin: const EdgeInsets.all(3),
                    decoration: ShapeDecoration(
                      color: t.swatch,
                      shape: inkShape(_swatchRadius),
                    ),
                    foregroundDecoration: ShapeDecoration(
                      shape: inkShape(
                        _swatchRadius,
                        outline: p.inkOutline,
                        width: 1.5,
                      ),
                    ),
                    child: ClipPath(
                      clipper: ShapeBorderClipper(
                        shape: inkShape(_swatchRadius),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                              child: Text(
                                'Aa',
                                style: ts(F.title3, w: w7, c: t.accent(p.dark)),
                              ),
                            ),
                          ),
                          Container(
                            height: 28,
                            color: t.accent(p.dark),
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
                                    SFIcons.checkmark,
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
                ),
              ),
          ],
        );
      },
    );
  }
}

const _swatchRadius = 18.0;

/// 選中的外圈：沿著色票同一條路徑往外描，1 的縫加 2 的圈
class _SwatchRing extends CustomPainter {
  _SwatchRing(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final path = inkShape(_swatchRadius)
        .getOuterPath((Offset.zero & size).deflate(3));
    final stroke = Paint()..style = PaintingStyle.stroke;
    canvas.saveLayer((Offset.zero & size).inflate(3), Paint());
    canvas.drawPath(
      path,
      stroke
        ..color = color
        ..strokeWidth = 6,
    );
    canvas.drawPath(
      path,
      stroke
        ..blendMode = BlendMode.clear
        ..strokeWidth = 2,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SwatchRing old) => old.color != color;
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

/// 清單捲到底部按鈕列前淡出，不要被一刀切掉（iOS 的 bottomBarFade）
class BottomFade extends StatelessWidget {
  const BottomFade({
    super.key,
    required this.child,
    this.height = 28,
    this.top = 0,
  });
  final Widget child;
  final double height;

  /// 上緣也要淡出的高度（課文頁捲到頁首底下時）
  final double top;
  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (r) {
      final fits = r.height > height + top;
      return LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          top > 0 && fits ? Colors.transparent : Colors.black,
          Colors.black,
          Colors.black,
          Colors.transparent,
        ],
        stops: [
          0,
          fits ? top / r.height : 0,
          fits ? 1 - height / r.height : 0,
          1,
        ],
      ).createShader(r);
    },
    child: child,
  );
}

/// 一列裡的英文（可帶詞性標籤），後面接中文意思：最多佔畫面 45%（有標籤 55%），
/// 更長（片語、加大字級）就縮小，不把一列擠爆
class RowWord extends StatelessWidget {
  const RowWord(this.text, {super.key, required this.style, this.after});
  final String text;
  final TextStyle style;
  final Widget? after;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxWidth: MediaQuery.sizeOf(context).width * (after == null ? .45 : .55),
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(text, maxLines: 1, style: style),
          if (after != null) ...[const SizedBox(width: 5), after!],
        ],
      ),
    ),
  );
}
