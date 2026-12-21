// 字庫戰爭共用的小元件：單字磚、敵人磚、詞性徽章、站位點、血量框、護盾、傷害數字
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../ink.dart';
import '../theme.dart';
import 'ww_data.dart';
import 'ww_engine.dart';
import '../squircle.dart';
import '../sf_icons.dart';

const wwPosName = {'v': '動', 'n': '名', 'a': '形', 'd': '副', '': '他'};

Color wwCost(Palette p, int c) => [
  p.card,
  p.knowGreen,
  p.hsnuSkyFill,
  p.hsnuMagentaFill,
  p.unsureYellow,
  p.againPink,
][c.clamp(1, 6) - 1];

/// 角色卡的細邊：和區塊底色同色的 1 費卡也看得出輪廓
Color wwEdge(Palette p) => p.ink.withValues(alpha: .22);
Color wwPosColor(Palette p, String pos) =>
    {'v': p.hsnuMagenta, 'n': p.hsnuNavy, 'a': p.accent, 'd': p.hsnuSky}[pos] ??
    Colors.grey;

Widget wwBadge(Palette p, String pos) => pos.isEmpty
    ? const SizedBox()
    : Container(
        width: 15,
        height: 15,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: p.ink.withValues(alpha: .7)),
        ),
        child: Text(
          pos,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.bold,
            height: 1,
          ),
        ),
      );

Widget wwDots(Palette p, WWPost post) => Column(
  mainAxisSize: MainAxisSize.min,
  children: [
    for (var i = 0; i < 2; i++)
      Container(
        margin: const EdgeInsets.symmetric(vertical: 1.5),
        width: 6,
        height: 6,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: (i == 0 ? post != WWPost.back : post != WWPost.field)
              ? p.ink
              : null,
          border: Border.all(color: p.ink.withValues(alpha: .7), width: 1),
        ),
      ),
  ],
);

/// 血量框：從底部往上，比例就是剩下的血量
class WWHealthFrame extends StatelessWidget {
  final double? ratio;
  final Widget child;
  final Color color;
  const WWHealthFrame({
    super.key,
    required this.ratio,
    required this.child,
    required this.color,
  });
  @override
  Widget build(BuildContext context) {
    if (ratio == null) return child;
    final r = ratio!.clamp(0.0, 1.0);
    return Stack(
      children: [
        Positioned.fill(child: child),
        Positioned.fill(
          child: IgnorePointer(
            child: ClipRect(
              clipper: _BottomClip(r),
              child: Container(
                decoration: ShapeDecoration(
                  shape: SquircleBorder(
                    radius: Radii.section,
                    side: BorderSide(color: color, width: 3),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BottomClip extends CustomClipper<Rect> {
  final double r;
  _BottomClip(this.r);
  @override
  Rect getClip(Size s) =>
      Rect.fromLTWH(0, s.height * (1 - r), s.width, s.height * r);
  @override
  bool shouldReclip(_BottomClip o) => o.r != r;
}

Widget wwToken(Palette p, WWUnit u, double h, {double? hp}) {
  final tok = Container(
    height: h,
    decoration: ShapeDecoration(
      color: wwCost(p, u.level ?? 1),
      shape: SquircleBorder(
        radius: Radii.section,
        side: BorderSide(color: wwEdge(p), width: 1.2),
      ),
    ),
    child: Stack(
      alignment: Alignment.center,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 17),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '★' * u.star,
                    style: const TextStyle(fontSize: 10, color: Colors.orange),
                  ),
                  if (wwPuller(u.name))
                    const Icon(SFIcons.forwardFill, size: 10),
                ],
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  u.name,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
        Positioned(left: 5, child: wwBadge(p, u.pos)),
        Positioned(right: 8, child: wwDots(p, wwPost(u.name))),
      ],
    ),
  );
  return Opacity(
    opacity: (hp ?? 1) <= 0 ? .25 : 1,
    child: WWHealthFrame(
      ratio: hp == null ? null : hp / u.hp,
      color: p.accent,
      child: tok,
    ),
  );
}

Widget wwFoeToken(Palette p, WWUnit f, {double? hp, double h = 56}) => Opacity(
  opacity: (hp ?? 1) <= 0 ? .25 : 1,
  child: WWHealthFrame(
    ratio: hp == null ? null : hp / f.hp,
    color: p.accent,
    child: Container(
      constraints: const BoxConstraints(maxWidth: 64),
      height: h,
      decoration: inkDecoration(
        p,
        fill: Color.alphaBlend(Colors.red.withValues(alpha: .35), p.card),
        radius: Radii.section,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            f.name == '頭目' ? SFIcons.crownFill : SFIcons.shieldFill,
            size: f.name == '頭目' ? 22 : 16,
          ),
          if (f.weak != null)
            Text(
              '↓${f.weak} ↑${f.eager}',
              maxLines: 1,
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
            ),
        ],
      ),
    ),
  ),
);

/// 護盾：藍框和底下的數字
Widget wwShield(Palette p, double value, Widget child) {
  if (value <= .5) return child;
  return Stack(
    clipBehavior: Clip.none,
    children: [
      Positioned(
        left: -3,
        right: -3,
        top: -3,
        bottom: -3,
        child: Container(
          decoration: ShapeDecoration(
            shape: SquircleBorder(
              radius: Radii.section + 3,
              side: BorderSide(color: p.hsnuSky, width: 2),
            ),
          ),
        ),
      ),
      child,
      Positioned(
        bottom: -8,
        left: 0,
        right: 0,
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: inkDecoration(
              p,
              fill: Color.alphaBlend(p.hsnuSky, p.card),
              radius: 10,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(SFIcons.shieldFill, size: 9, color: Colors.white),
                Text(
                  '${value.ceil()}',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

/// 先放得很大、淡入，再重重縮回原大小；最後一段落下後 0.5 秒淡出
class WWDamageNumber extends StatefulWidget {
  final int damage;
  final Color color;
  final bool crit, lucky;
  final double delay, lastDelay;
  const WWDamageNumber({
    super.key,
    required this.damage,
    required this.color,
    required this.crit,
    required this.lucky,
    required this.delay,
    required this.lastDelay,
  });
  @override
  State<WWDamageNumber> createState() => _WWDamageNumberState();
}

class _WWDamageNumberState extends State<WWDamageNumber>
    with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );
  bool gone = false;
  Timer? t1, t2;
  @override
  void initState() {
    super.initState();
    t1 = Timer(Duration(milliseconds: (widget.delay * 1000).round()), () {
      if (mounted) c.forward();
    });
    t2 = Timer(
      Duration(milliseconds: ((widget.lastDelay + .5) * 1000).round()),
      () {
        if (mounted) setState(() => gone = true);
      },
    );
  }

  @override
  void dispose() {
    t1?.cancel();
    t2?.cancel();
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final size = w.crit && w.lucky
        ? 36.0
        : w.crit
        ? 32.0
        : w.lucky
        ? 27.0
        : 23.0;
    return AnimatedBuilder(
      animation: c,
      builder: (_, __) {
        final t = Curves.easeOutBack.transform(c.value);
        return AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: gone || c.value == 0 ? 0 : 1,
          child: Transform.scale(
            scale: 2.8 - 1.8 * t,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (w.crit || w.lucky)
                  Text(
                    w.crit && w.lucky
                        ? '幸運暴擊'
                        : w.crit
                        ? '暴擊'
                        : '幸運',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: w.color,
                    ),
                  ),
                Text(
                  '${w.damage}',
                  style: TextStyle(
                    fontSize: size,
                    fontWeight: FontWeight.bold,
                    color: w.color,
                    shadows: [
                      Shadow(
                        color: Theme.of(context).scaffoldBackgroundColor,
                        blurRadius: 2,
                      ),
                      Shadow(
                        color: Theme.of(context).scaffoldBackgroundColor,
                        blurRadius: 2,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

List<String> wwEffects(String pos) {
  String p(String k, int i) => '${(WWBalance.list(k)[i] * 100).round()}%';
  switch (pos) {
    case 'v':
      return [
        '攻擊 +15%；行動打全部敵人',
        '攻擊 +35%、連擊 30%；羈絆傷害加倍',
        '攻擊 +60%、連擊 60%、破盾 1.5 倍；羈絆傷害三倍',
      ];
    case 'n':
      return [
        '護盾；行動破盾並給傷害最高者攻擊 +${p('traitBuff', 0)}',
        '護盾加厚、減傷 20%；攻擊 +${p('traitBuff', 1)}',
        '護盾更厚、反傷 30%；攻擊 +${p('traitBuff', 2)}',
      ];
    case 'a':
      return [
        '暴擊 20%；行動重擊並給傷害最高者速度 +${p('traitHaste', 0)}',
        '暴擊 40%；速度 +${p('traitHaste', 1)}',
        '暴擊 65%、暴擊回血；速度 +${p('traitHaste', 2)}',
      ];
    default:
      return [
        '速度 +15%；行動追擊三下並拉條傷害最高者 ${p('traitPull', 0)}',
        '速度 +30%、行動後拉條 10%；拉條 ${p('traitPull', 1)}',
        '速度 +50%、定期推敵人；行動讓全員立刻行動',
      ];
  }
}

/// 節點過場：主色滿版，兩條橫線展開、大字從放大縮回
class WWNodeSplash extends StatelessWidget {
  final String title;
  const WWNodeSplash({super.key, required this.title});
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final parts = title.split('・');
    return Container(
      color: p.accent,
      alignment: Alignment.center,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeOutBack,
        builder: (_, v, __) {
          final o = Curves.easeOut.transform(v.clamp(0.0, 1.0));
          Widget line() => Container(
            width: 260 * v.clamp(0.0, 1.0),
            height: 3,
            color: p.onAccent,
          );
          return Opacity(
            opacity: o,
            child: Transform.scale(
              scale: 1.6 - .6 * v,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  line(),
                  const SizedBox(height: 16),
                  Text(
                    parts.last,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 52,
                      fontWeight: FontWeight.bold,
                      color: p.onAccent,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    parts.sublist(0, parts.length - 1).join('・'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: p.onAccent,
                    ),
                  ),
                  const SizedBox(height: 16),
                  line(),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
