// 升星演出：兩張字卡從兩側滑向中間相撞，一圈細環擴散、卡片被光掃過，新的一顆星落下
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../squircle.dart';
import '../sf_icons.dart';

const _gold = Color(0xFFE0A100);

class WWMergeFx extends StatefulWidget {
  final String term;
  final int from, to;
  final VoidCallback onDone;
  const WWMergeFx({
    super.key,
    required this.term,
    required this.from,
    required this.to,
    required this.onDone,
  });
  @override
  State<WWMergeFx> createState() => _WWMergeFxState();
}

class _WWMergeFxState extends State<WWMergeFx>
    with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..forward().whenComplete(widget.onDone);
  bool _hit = false;

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  double _seg(double t, double a, double b, [Curve k = Curves.linear]) =>
      k.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  Widget _card(
    Palette p, {
    required List<Widget> stars,
    double glow = 0,
    double shine = -1,
  }) {
    final card = Container(
      width: 150,
      height: 104,
      decoration: ShapeDecoration(
        color: p.card,
        shadows: [
          BoxShadow(
            color: _gold.withValues(alpha: .35 * glow),
            blurRadius: 28,
            spreadRadius: 1,
          ),
        ],
        shape: SquircleBorder(
          radius: Radii.section,
          side: BorderSide(
            color: Color.lerp(p.separator, _gold, glow)!,
            width: 1 + glow * 1.5,
          ),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            height: 22,
            child: Row(mainAxisSize: MainAxisSize.min, children: stars),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                widget.term,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: p.ink,
                ),
              ),
            ),
          ),
        ],
      ),
    );
    if (shine < 0 || shine > 1) return card;
    // 一道斜光掃過卡片
    return ClipPath(
      clipper: ShapeBorderClipper(shape: SquircleBorder(radius: Radii.section)),
      child: Stack(
        children: [
          card,
          Positioned.fill(
            child: IgnorePointer(
              child: Transform.translate(
                offset: Offset(-150 + 300 * shine, 0),
                child: Transform(
                  transform: Matrix4.skewX(-.45),
                  child: Container(
                    width: 46,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.white.withValues(alpha: 0),
                          Colors.white.withValues(alpha: .45),
                          Colors.white.withValues(alpha: 0),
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
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    Widget star(bool on, double s) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1.5),
      child: Transform.scale(
        scale: s,
        child: Icon(
          SFIcons.starFill,
          size: 21,
          color: on ? _gold : _gold.withValues(alpha: .55),
        ),
      ),
    );
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: c,
        builder: (_, __) {
          final t = c.value;
          final fade = 1 - _seg(t, .82, 1);
          final dim = _seg(t, 0, .12);
          final approach = _seg(t, .08, .36, Curves.easeInCubic);
          final impact = _seg(t, .36, .62, Curves.easeOutCubic);
          if (t >= .36 && !_hit) {
            _hit = true;
            HapticFeedback.mediumImpact();
          }
          final merged = t >= .36;
          final settle = _seg(t, .36, .6, Curves.elasticOut);
          final newStar = _seg(t, .5, .72, Curves.easeOutBack);
          return Opacity(
            opacity: fade,
            child: Container(
              color: p.bg.withValues(alpha: .66 * dim),
              alignment: Alignment.center,
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  // 相撞瞬間：極短的白閃＋兩圈細環
                  if (merged) ...[
                    for (final (i, d) in [0.0, .12].indexed)
                      Builder(
                        builder: (_) {
                          final r = _seg(t, .36 + d, .78, Curves.easeOutCubic);
                          return Container(
                            width: 90 + 380 * r,
                            height: 90 + 380 * r,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: (i == 0 ? _gold : p.accent).withValues(
                                  alpha: .7 * (1 - r),
                                ),
                                width: 2.2 - r * 1.6,
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                  if (!merged) ...[
                    Transform.translate(
                      offset: Offset(
                        -(1 - approach) * 190 - 8,
                        (1 - approach) * -8,
                      ),
                      child: Opacity(
                        opacity: .55 + .45 * approach,
                        child: Transform.rotate(
                          angle: -.05 * (1 - approach),
                          child: _card(
                            p,
                            stars: [
                              for (var i = 0; i < widget.from; i++)
                                star(true, 1),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Transform.translate(
                      offset: Offset(
                        (1 - approach) * 190 + 8,
                        (1 - approach) * 8,
                      ),
                      child: Opacity(
                        opacity: .55 + .45 * approach,
                        child: Transform.rotate(
                          angle: .05 * (1 - approach),
                          child: _card(
                            p,
                            stars: [
                              for (var i = 0; i < widget.from; i++)
                                star(true, 1),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ] else
                    Transform.scale(
                      scale: 1.14 - .14 * settle,
                      child: _card(
                        p,
                        glow:
                            _seg(t, .36, .55) * (1 - _seg(t, .7, .85)) * .8 +
                            .2 * _seg(t, .55, .7),
                        shine: _seg(t, .46, .74, Curves.easeInOut),
                        stars: [
                          for (var i = 0; i < widget.to; i++)
                            i < widget.from
                                ? star(true, 1)
                                : star(
                                    true,
                                    newStar *
                                        (1 + .35 * math.sin(newStar * math.pi)),
                                  ),
                        ],
                      ),
                    ),
                  if (merged)
                    Positioned(
                      top: 0,
                      bottom: 0,
                      child: Align(
                        alignment: const Alignment(0, .34),
                        child: Opacity(
                          opacity: _seg(t, .56, .72),
                          child: Transform.translate(
                            offset: Offset(0, 8 * (1 - _seg(t, .56, .72))),
                            child: const Text(
                              '升星',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 6,
                                color: _gold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (impact > 0 && impact < 1)
                    Container(
                      width: 150,
                      height: 104,
                      decoration: ShapeDecoration(
                        color: Colors.white.withValues(
                          alpha: .28 * (1 - impact),
                        ),
                        shape: SquircleBorder(
                          radius: Radii.section,
                          side: BorderSide.none,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
