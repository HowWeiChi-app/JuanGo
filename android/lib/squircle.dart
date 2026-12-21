// iOS 超圓角（RoundedRectangle style: .continuous）的自畫版本。
// Flutter 的 ContinuousRectangleBorder 形狀跟 iOS 不同，所以直接畫超橢圓角。
// 參數來自 iOS 截圖上 Dev 版卡片角落的輪廓擬合：角的範圍約 1.32 倍半徑、超橢圓指數約 2.85。

import 'dart:math';
import 'dart:ui' show lerpDouble;
import 'package:flutter/painting.dart';

class SquircleBorder extends ShapeBorder {
  const SquircleBorder({this.radius = 0, this.side = BorderSide.none, this.topOnly = false});

  /// iOS 的圓角數值（pt），例如 section 是 26
  final double radius;
  final BorderSide side;

  /// 只圓上面兩個角（底下兩角是直的）：給 sheet 用，和 iOS 的 sheet 一樣
  final bool topOnly;

  /// 角落範圍與半徑的比（擬合值）
  static const double _extent = 1.32;

  /// 超橢圓指數（擬合值）
  static const double _n = 2.85;

  static const int _steps = 24;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      _path(rect.deflate(side.width));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _path(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.width == 0) return;
    canvas.drawPath(_path(rect.deflate(side.width / 2)), side.toPaint());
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

  /// 角落的超橢圓：(cx, cy) 是外框角點，sx、sy 是水平、垂直方向的範圍，
  /// sx、sy 都會被夾到半個寬、半個高，所以高度不夠時整條邊都是曲線（沒有直線段）
  void _corner(Path p, double cx, double cy, double sx, double sy, double dx, double dy,
      {required bool reverse, required double n}) {
    for (var i = 0; i <= _steps; i++) {
      final t = (reverse ? (_steps - i) : i) / _steps * pi / 2;
      final a = pow(cos(t), 2 / n).toDouble();
      final b = pow(sin(t), 2 / n).toDouble();
      final x = cx + dx * sx * (1 - a);
      final y = cy + dy * sy * (1 - b);
      if (i == 0 && p.computeMetrics().isEmpty) {
        p.moveTo(x, y);
      } else {
        p.lineTo(x, y);
      }
    }
  }

  Path _path(Rect r) {
    // 固定半徑：超過半個寬或半個高就夾住，整段都是超圓角（等比例，端點不會被拉扁）
    final want = radius * _extent;
    final s = min(min(want, r.width / 2), r.height / 2);
    // 被夾住時（膠囊按鈕、圓鈕）端點接近半圓，改用正圓的指數；沒夾住用擬合的超橢圓
    final n = want > s ? 2.0 : _n;
    final p = Path();
    if (s <= 0) return p..addRect(r);
    // 順時針：左上 → 右上 → 右下 → 左下
    _corner(p, r.left, r.top, s, s, 1, 1, reverse: false, n: n);
    _corner(p, r.right, r.top, s, s, -1, 1, reverse: true, n: n);
    if (topOnly) {
      // 底下兩角直接連成直線（sheet 貼著螢幕底邊）
      p.lineTo(r.right, r.bottom);
      p.lineTo(r.left, r.bottom);
      return p..close();
    }
    _corner(p, r.right, r.bottom, s, s, -1, -1, reverse: false, n: n);
    _corner(p, r.left, r.bottom, s, s, 1, -1, reverse: true, n: n);
    return p..close();
  }
}
