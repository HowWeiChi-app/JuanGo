// 字庫戰爭共用的小元件：單字磚、敵人磚、詞性徽章、站位點、血量框、護盾、傷害數字
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../theme.dart';
import 'ww_data.dart';
import 'ww_engine.dart';

const wwPosName = {'v': '動', 'n': '名', 'a': '形', 'd': '副', '': '他'};

Color wwCost(Palette p, int c) => [p.card, p.knowGreen, p.hsnuSkyFill, p.hsnuMagentaFill, p.unsureYellow, p.againPink][c.clamp(1, 6) - 1];
Color wwPosColor(Palette p, String pos) => {'v': p.hsnuMagenta, 'n': p.hsnuNavy, 'a': p.accent, 'd': p.hsnuSky}[pos] ?? Colors.grey;

Widget wwBadge(Palette p, String pos) => pos.isEmpty
    ? const SizedBox()
    : Container(
        width: 15,
        height: 15,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.ink.withValues(alpha: .7))),
        child: Text(pos, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, height: 1)));

Widget wwDots(Palette p, WWPost post) => Column(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < 2; i++)
        Container(
          margin: const EdgeInsets.symmetric(vertical: 1.5),
          width: 6,
          height: 6,
          decoration: BoxDecoration(shape: BoxShape.circle, color: (i == 0 ? post != WWPost.back : post != WWPost.field) ? p.ink : null, border: Border.all(color: p.ink.withValues(alpha: .7), width: 1)),
        ),
    ]);

/// 血量框：從底部往上，比例就是剩下的血量
class WWHealthFrame extends StatelessWidget {
  final double? ratio;
  final Widget child;
  final Color color;
  const WWHealthFrame({super.key, required this.ratio, required this.child, required this.color});
  @override
  Widget build(BuildContext context) {
    if (ratio == null) return child;
    final r = ratio!.clamp(0.0, 1.0);
    return Stack(children: [
      Positioned.fill(child: child),
      Positioned.fill(
        child: IgnorePointer(
          child: ClipRect(
            clipper: _BottomClip(r),
            child: Container(decoration: BoxDecoration(borderRadius: BorderRadius.circular(Radii.section), border: Border.all(color: color, width: 3))),
          ),
        ),
      ),
    ]);
  }
}

class _BottomClip extends CustomClipper<Rect> {
  final double r;
  _BottomClip(this.r);
  @override
  Rect getClip(Size s) => Rect.fromLTWH(0, s.height * (1 - r), s.width, s.height * r);
  @override
  bool shouldReclip(_BottomClip o) => o.r != r;
}

Widget wwToken(Palette p, WWUnit u, double h, {double? hp}) {
  final tok = Container(
    height: h,
    decoration: BoxDecoration(color: wwCost(p, u.level ?? 1), borderRadius: BorderRadius.circular(Radii.section)),
    child: Stack(alignment: Alignment.center, children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 17),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Text('★' * u.star, style: const TextStyle(fontSize: 10, color: Colors.orange)),
            if (wwPuller(u.name)) const Icon(Icons.fast_forward, size: 10),
          ]),
          FittedBox(fit: BoxFit.scaleDown, child: Text(u.name, maxLines: 1, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold))),
        ]),
      ),
      Positioned(left: 5, child: wwBadge(p, u.pos)),
      Positioned(right: 8, child: wwDots(p, wwPost(u.name))),
    ]),
  );
  return Opacity(opacity: (hp ?? 1) <= 0 ? .25 : 1, child: WWHealthFrame(ratio: hp == null ? null : hp / u.hp, color: p.accent, child: tok));
}

Widget wwFoeToken(Palette p, WWUnit f, {double? hp, double h = 56}) => Opacity(
      opacity: (hp ?? 1) <= 0 ? .25 : 1,
      child: WWHealthFrame(
        ratio: hp == null ? null : hp / f.hp,
        color: p.accent,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 64),
          height: h,
          decoration: BoxDecoration(color: Colors.red.withValues(alpha: .35), borderRadius: BorderRadius.circular(Radii.section)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(f.name == '頭目' ? Icons.workspace_premium : Icons.blur_on, size: f.name == '頭目' ? 22 : 16),
            if (f.weak != null) Text('↓${f.weak} ↑${f.eager}', maxLines: 1, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
          ]),
        ),
      ),
    );

/// 護盾：藍框和底下的數字
Widget wwShield(Palette p, double value, Widget child) {
  if (value <= .5) return child;
  return Stack(clipBehavior: Clip.none, children: [
    Positioned.fill(child: Container(margin: const EdgeInsets.all(-3), decoration: BoxDecoration(borderRadius: BorderRadius.circular(Radii.section + 3), border: Border.all(color: p.hsnuSky, width: 2)))),
    child,
    Positioned(
      bottom: -8,
      left: 0,
      right: 0,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(color: p.hsnuSky, borderRadius: BorderRadius.circular(10)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.shield, size: 9, color: Colors.white), Text('${value.ceil()}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white))]),
        ),
      ),
    ),
  ]);
}

/// 先放得很大、淡入，再重重縮回原大小；最後一段落下後 0.5 秒淡出
class WWDamageNumber extends StatefulWidget {
  final int damage;
  final Color color;
  final bool crit, lucky;
  final double delay, lastDelay;
  const WWDamageNumber({super.key, required this.damage, required this.color, required this.crit, required this.lucky, required this.delay, required this.lastDelay});
  @override
  State<WWDamageNumber> createState() => _WWDamageNumberState();
}

class _WWDamageNumberState extends State<WWDamageNumber> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 280));
  bool gone = false;
  Timer? t1, t2;
  @override
  void initState() {
    super.initState();
    t1 = Timer(Duration(milliseconds: (widget.delay * 1000).round()), () { if (mounted) c.forward(); });
    t2 = Timer(Duration(milliseconds: ((widget.lastDelay + .5) * 1000).round()), () { if (mounted) setState(() => gone = true); });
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
    final size = w.crit && w.lucky ? 36.0 : w.crit ? 32.0 : w.lucky ? 27.0 : 23.0;
    return AnimatedBuilder(
      animation: c,
      builder: (_, __) {
        final t = Curves.easeOutBack.transform(c.value);
        return AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: gone || c.value == 0 ? 0 : 1,
          child: Transform.scale(
            scale: 2.8 - 1.8 * t,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (w.crit || w.lucky) Text(w.crit && w.lucky ? '幸運暴擊' : w.crit ? '暴擊' : '幸運', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: w.color)),
              Text('${w.damage}', style: TextStyle(fontSize: size, fontWeight: FontWeight.bold, color: w.color, shadows: [Shadow(color: Theme.of(context).scaffoldBackgroundColor, blurRadius: 2), Shadow(color: Theme.of(context).scaffoldBackgroundColor, blurRadius: 2)])),
            ]),
          ),
        );
      },
    );
  }
}
