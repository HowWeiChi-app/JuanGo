// 墨線硬陰影語言（對應 iOS 的 outlinedHardShadow、OutlinedPressBox 與紙質磨砂底紋 PaperGrainView）。
// 卡片：不透明底色＋1.5 的墨線外框＋右下角實心、不模糊的位移陰影。按下時卡片往陰影方向下沉、陰影收起。

import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'services.dart' show Feedback2;
import 'squircle.dart';
import 'theme.dart';

/// 墨線粗細與位移（iOS：lineWidth 1.5、shadowOffset (1.5, 2)）
const inkLine = 1.5;
const inkShiftX = 1.5, inkShiftY = 2.0;
const inkShift = Offset(inkShiftX, inkShiftY);

/// iOS 的 continuous 超圓角（見 squircle.dart）：半徑直接用 iOS 的數值
SquircleBorder inkShape(
  double radius, {
  Color? outline,
  double width = inkLine,
}) => SquircleBorder(
  radius: radius,
  side: outline == null
      ? BorderSide.none
      : BorderSide(color: outline, width: width),
);

/// 墨線硬陰影卡片。fill 沒給就是區塊卡片色；底色一定要不透明，否則陰影會從底下透出來
class InkBox extends StatelessWidget {
  const InkBox({
    super.key,
    required this.child,
    this.fill,
    this.radius = Radii.section,
    this.padding,
    this.margin,
  });
  final Widget child;
  final Color? fill;
  final double radius;
  final EdgeInsetsGeometry? padding, margin;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      // 陰影要留在盒子外面：右、下各讓出位移量，外層（捲動區、置中欄）才不會把它切掉
      padding: const EdgeInsets.only(right: inkLine, bottom: inkShiftY),
      child: InkDecor(
        fill: fill ?? p.card,
        radius: radius,
        padding: padding,
        margin: margin,
        pressed: false,
        child: child,
      ),
    );
  }
}

/// 畫出 InkBox 的外框、底色與陰影。pressed 時陰影收起、內容往陰影方向位移
class InkDecor extends StatelessWidget {
  const InkDecor({
    super.key,
    required this.child,
    required this.fill,
    required this.radius,
    required this.pressed,
    this.padding,
    this.margin,
  });
  final Widget child;
  final Color fill;
  final double radius;
  final bool pressed;
  final EdgeInsetsGeometry? padding, margin;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    // 用 DecoratedBox 而不是 Container：Container 會把邊線的 padding（1.5）加進尺寸，圓鈕就會比設定的大一圈、被擠壓時變扁
    final body = DecoratedBox(
      decoration: ShapeDecoration(
        color: fill,
        shape: inkShape(radius, outline: p.inkOutline),
        shadows: pressed
            ? const []
            : [BoxShadow(color: p.inkShadow, offset: inkShift, blurRadius: 0)],
      ),
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: inkShape(radius)),
        clipBehavior: Clip.antiAlias,
        child: padding == null
            ? child
            : Padding(padding: padding!, child: child),
      ),
    );
    final framed = margin == null
        ? body
        : Padding(padding: margin!, child: body);
    // 按下時整塊往陰影方向位移（和 iOS 的 OutlinedPressBox 一樣），位移有動畫
    return TweenAnimationBuilder<Offset>(
      tween: Tween(end: pressed ? inkShift : Offset.zero),
      // iOS：OutlinedPressBox 的 .snappy(duration: 0.12)，按下與放開同速
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      builder: (_, o, child) => Transform.translate(offset: o, child: child),
      child: framed,
    );
  }
}

/// 可按的墨線卡片（膠囊按鈕、圓鈕、選項方塊）。按下時整塊往下沉、透明度降到 .72，陰影收起，放開後回彈
class InkPress extends StatefulWidget {
  const InkPress({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.fill,
    this.radius = Radii.section,
    this.padding,
    this.label,
    this.enabled = true,
    this.dimWhenOff = true,
  });
  final Widget child;
  final VoidCallback? onTap, onLongPress;

  /// 沒有 onTap 時是否變淡（.4）。外層已經有點擊（例如選單 Tap）時設成 false，圓鈕才不會變灰
  final bool dimWhenOff;
  final Color? fill;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final String? label;
  final bool enabled;

  @override
  State<InkPress> createState() => _InkPressState();
}

class _InkPressState extends State<InkPress> {
  bool _down = false;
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
    final on = widget.enabled && widget.onTap != null;
    return Semantics(
      button: true,
      enabled: on,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: on ? (_) => _set(true) : null,
        onTapUp: on
            ? (_) {
                Feedback2.light();
                _set(false);
              }
            : null,
        onTapCancel: on ? () => _set(false) : null,
        onTap: on ? widget.onTap : null,
        onLongPress: widget.onLongPress,
        child: Padding(
          padding: const EdgeInsets.only(right: inkLine, bottom: inkShiftY),
          child: AnimatedOpacity(
            // 停用的 .4 蓋整塊；按下的 .72 只淡內容（和 iOS 的 OutlinedPressBox 一樣，底色與墨線維持不透明）
            duration: const Duration(milliseconds: 160),
            opacity: !on && widget.dimWhenOff ? .4 : 1,
            child: InkDecor(
              fill: widget.fill ?? p.card,
              radius: widget.radius,
              pressed: _down,
              padding: widget.padding,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 120),
                opacity: _down ? .72 : 1,
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 墨線硬陰影的 BoxDecoration：給已經是 Container 的地方直接用（不必換成 InkBox）
ShapeDecoration inkDecoration(
  Palette p, {
  Color? fill,
  double radius = Radii.section,
  Color? outline,
  double outlineWidth = inkLine,
  Offset shift = inkShift,
}) => ShapeDecoration(
  color: fill ?? p.card,
  shape: inkShape(
    radius,
    outline: outline ?? p.inkOutline,
    width: outlineWidth,
  ),
  shadows: [BoxShadow(color: p.inkShadow, offset: shift, blurRadius: 0)],
);

/// 紙質磨砂底紋：128×128 無縫噪點磚，和 iOS 的 PaperGrainView 用同一組 LCG 種子生成。
/// 淺色用正片疊底（乘數 .91～1），深色用柔光（以中性灰為準），兩者都壓在主題底色上面
class PaperGrain extends StatefulWidget {
  const PaperGrain({super.key});
  @override
  State<PaperGrain> createState() => _PaperGrainState();
}

class _PaperGrainState extends State<PaperGrain> {
  static ui.Image? _tileLight, _tileDark;
  static Future<void>? _loading;

  ui.Image? _image(bool dark) => dark ? _tileDark : _tileLight;

  @override
  void initState() {
    super.initState();
    _loading ??= _build().then((_) {});
    _loading!.then((_) {
      if (mounted) setState(() {});
    });
  }

  static Future<void> _build() async {
    const size = 128;
    final light = Uint8List(size * size * 4);
    final dark = Uint8List(size * size * 4);
    var state = 0x5DEECE66D;
    for (var i = 0; i < size * size; i++) {
      // 與 iOS 相同的 64 位元 LCG（Dart 的 int 會回捲，結果一致）
      state = state * 6364136223846793005 + 1442695040888963407;
      final v = (state >> 56) & 0xFF;
      final q = i * 4;
      // 淺色：灰階乘數 1 - .09 + .09 × v/255，整張不透明，配合 multiply 使用
      final m = (255 * (1 - .09 + .09 * v / 255)).round();
      light[q] = m;
      light[q + 1] = m;
      light[q + 2] = m;
      light[q + 3] = 255;
      // 深色：以 128 為中性灰，偏差縮到 14%（對應 iOS 柔光 .14 的強度），只做出很淡的紋理
      final g = (128 + (v - 128) * .14).round();
      dark[q] = g;
      dark[q + 1] = g;
      dark[q + 2] = g;
      dark[q + 3] = 255;
    }
    _tileLight = await _decode(light);
    _tileDark = await _decode(dark);
  }

  static Future<ui.Image> _decode(Uint8List px) {
    final c = Completer<ui.Image>();
    ui.decodeImageFromPixels(px, 128, 128, ui.PixelFormat.rgba8888, c.complete);
    return c.future;
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final img = _image(dark);
    if (img == null) return const SizedBox.expand();
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _GrainPainter(img, dark),
      ),
    );
  }
}

class _GrainPainter extends CustomPainter {
  _GrainPainter(this.image, this.dark);
  final ui.Image image;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final shader = ui.ImageShader(
      image,
      ui.TileMode.repeated,
      ui.TileMode.repeated,
      Float64List.fromList([
        1, 0, 0, 0, //
        0, 1, 0, 0,
        0, 0, 1, 0,
        0, 0, 0, 1,
      ]),
    );
    final paint = Paint()
      ..shader = shader
      ..blendMode = dark ? BlendMode.softLight : BlendMode.multiply;
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(_GrainPainter old) =>
      old.image != image || old.dark != dark;
}

/// 頁面底：主題底色加上紙質磨砂。取代各處直接塗 p.bg 的寫法
class PaperBackground extends StatelessWidget {
  const PaperBackground({super.key, this.child});
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(child: ColoredBox(color: p.bg)),
        const Positioned.fill(child: IgnorePointer(child: PaperGrain())),
        ?child,
      ],
    );
  }
}
