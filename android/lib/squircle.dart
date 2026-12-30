// iOS 超圓角（RoundedRectangle、Capsule 的 .continuous）的自畫版本，和 iPhone 是同一條曲線。
// Flutter 的 ContinuousRectangleBorder 形狀跟 iOS 不同，所以直接畫貝茲曲線。
// 係數是從 SwiftUI 的 RoundedRectangle(cornerRadius:style:.continuous).path(in:) 讀出來的，單位是半徑。

import 'dart:math';
import 'dart:ui' show lerpDouble;

import 'package:flutter/painting.dart';

class SquircleBorder extends ShapeBorder {
  const SquircleBorder({
    this.radius = 0,
    this.side = BorderSide.none,
    this.topOnly = false,
  });

  /// iOS 的圓角數值（pt），例如 section 是 26
  final double radius;
  final BorderSide side;

  /// 只圓上面兩個角（底下兩角是直的）：給 sheet 用，和 iOS 的 sheet 一樣
  final bool topOnly;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      _path(rect.deflate(side.width), radius - side.width);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      _path(rect, radius);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.width == 0) return;
    // iOS 的 strokeBorder：外框往內縮半條線，半徑也減半條線
    final half = side.width / 2;
    canvas.drawPath(_path(rect.deflate(half), radius - half), side.toPaint());
  }

  @override
  ShapeBorder scale(double t) =>
      SquircleBorder(radius: radius * t, side: side.scale(t), topOnly: topOnly);

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is SquircleBorder
      ? SquircleBorder(
          radius: lerpDouble(a.radius, radius, t)!,
          side: BorderSide.lerp(a.side, side, t),
          topOnly: topOnly,
        )
      : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) => b is SquircleBorder
      ? SquircleBorder(
          radius: lerpDouble(radius, b.radius, t)!,
          side: BorderSide.lerp(side, b.side, t),
          topOnly: topOnly,
        )
      : super.lerpTo(b, t);

  /// 角落沿著一條邊的三個點（單位是半徑）：曲線起點、第一段的兩個控制點。
  /// 邊夠長時用完整的曲線，不夠長就從邊的中點開始，控制點跟著靠近（SwiftUI 的算法）
  static (double, double, double) _edge(double half) {
    const full = 1.52866495;
    if (half >= full) return (full, 1.08849001, .86840701);
    final k = (half - 1) / (full - 1);
    return (half, .96 + .12849001 * k, .82 + .04840701 * k);
  }

  Path _path(Rect rect, double radius) {
    // 半徑超過半個寬或半個高就夾住（膠囊、圓鈕）
    final r = min(radius, min(rect.width, rect.height) / 2);
    if (r <= 0) return Path()..addRect(rect);
    final (x0, x1, x2) = _edge(rect.width / 2 / r);
    final (y0, y1, y2) = _edge(rect.height / 2 / r);
    const a = .63149399, b = .07491140, c = .37282401, d = .16906001;
    final p = Path();
    // 一個角：從水平邊畫到垂直邊，back 是反方向。(cx, cy) 是外框角點，dx、dy 指向內側
    void corner(double cx, double cy, double dx, double dy, bool back) {
      void curve(List<double> v) => p.cubicTo(
        cx + dx * v[0] * r,
        cy + dy * v[1] * r,
        cx + dx * v[2] * r,
        cy + dy * v[3] * r,
        cx + dx * v[4] * r,
        cy + dy * v[5] * r,
      );
      if (back) {
        p.lineTo(cx, cy + dy * y0 * r);
        curve([0, y1, 0, y2, b, a]);
        curve([d, c, c, d, a, b]);
        curve([x2, 0, x1, 0, x0, 0]);
      } else {
        p.lineTo(cx + dx * x0 * r, cy);
        curve([x1, 0, x2, 0, a, b]);
        curve([c, d, d, c, b, a]);
        curve([0, y2, 0, y1, 0, y0]);
      }
    }

    // 順時針：左上 → 右上 → 右下 → 左下
    p.moveTo(rect.left, rect.top + y0 * r);
    corner(rect.left, rect.top, 1, 1, true);
    corner(rect.right, rect.top, -1, 1, false);
    if (topOnly) {
      // 底下兩角直接連成直線（sheet 貼著螢幕底邊）
      p.lineTo(rect.right, rect.bottom);
      p.lineTo(rect.left, rect.bottom);
      return p..close();
    }
    corner(rect.right, rect.bottom, -1, -1, true);
    corner(rect.left, rect.bottom, 1, -1, false);
    return p..close();
  }
}
