// 升星演出：金光擴散、星星四散，字卡彈出並多亮一顆星
import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

const _gold = Color(0xFFE0A100);

class WWMergeFx extends StatefulWidget {
  final String term;
  final int from, to;
  final VoidCallback onDone;
  const WWMergeFx({super.key, required this.term, required this.from, required this.to, required this.onDone});
  @override
  State<WWMergeFx> createState() => _WWMergeFxState();
}

class _WWMergeFxState extends State<WWMergeFx> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700))
    ..forward().whenComplete(widget.onDone);
  bool _buzzed = false;

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).scaffoldBackgroundColor;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: c,
        builder: (_, __) {
          final t = c.value;
          final fadeOut = t < .8 ? 1.0 : (1 - (t - .8) / .2);
          // 0~.3 卡片從小彈出；.3 光爆；.3~.55 新星彈入
          final pop = Curves.easeOutBack.transform((t / .3).clamp(0.0, 1.0));
          final burst = ((t - .3) / .5).clamp(0.0, 1.0);
          final star = Curves.elasticOut.transform(((t - .3) / .4).clamp(0.0, 1.0));
          if (t >= .3 && !_buzzed) {
            _buzzed = true;
            HapticFeedback.mediumImpact();
          }
          return Opacity(
            opacity: fadeOut.clamp(0.0, 1.0),
            child: Container(
              color: bg.withValues(alpha: .72 * (t < .1 ? t / .1 : 1)),
              alignment: Alignment.center,
              child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
                // 光暈
                Container(
                  width: 120 + 320 * burst,
                  height: 120 + 320 * burst,
                  decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [_gold.withValues(alpha: .55 * (1 - burst)), _gold.withValues(alpha: 0)])),
                ),
                // 星星四散
                for (var i = 0; i < 10; i++)
                  Transform.translate(
                    offset: Offset.fromDirection(i * math.pi / 5 + .3, 40 + 150 * Curves.easeOut.transform(burst)),
                    child: Opacity(opacity: (1 - burst).clamp(0.0, 1.0), child: Transform.rotate(angle: burst * 3, child: Icon(Icons.star_rounded, size: 10 + (i % 3) * 7, color: _gold))),
                  ),
                // 字卡
                Transform.scale(
                  scale: .3 + .7 * pop + .08 * math.sin(burst * math.pi),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 18),
                    decoration: BoxDecoration(color: Theme.of(context).cardColor, borderRadius: BorderRadius.circular(22), border: Border.all(color: _gold, width: 2.5), boxShadow: [BoxShadow(color: _gold.withValues(alpha: .5 * burst), blurRadius: 30)]),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        for (var i = 0; i < widget.to; i++)
                          Transform.scale(scale: i < widget.from ? 1 : star, child: Icon(Icons.star_rounded, size: 26, color: i < widget.from ? _gold.withValues(alpha: .6) : _gold)),
                      ]),
                      const SizedBox(height: 6),
                      Text(widget.term, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Opacity(opacity: star.clamp(0.0, 1.0), child: const Text('升星', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: _gold))),
                    ]),
                  ),
                ),
              ]),
            ),
          );
        },
      ),
    );
  }
}
