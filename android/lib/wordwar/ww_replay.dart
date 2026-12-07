// 戰鬥回放：照 iOS 的版面——頂端進度、行動條、敵方列、我方磚（血量框＋護盾）、傷害數字、排行
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../theme.dart';
import 'ww_data.dart';
import 'ww_engine.dart';
import 'ww_widgets.dart';

class WWReplay extends StatefulWidget {
  final WWResult result;
  final List<WWUnit> units;
  final int teamCount, foeCount;
  const WWReplay({super.key, required this.result, required this.units, required this.teamCount, required this.foeCount});
  @override
  State<WWReplay> createState() => _WWReplayState();
}

class _WWReplayState extends State<WWReplay> {
  int step = -1;
  bool playing = true;
  int fast = 1;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    _tick();
  }

  void _tick() {
    timer?.cancel();
    final n = widget.result.hits.length;
    final total = n == 0 ? 520 : (WWBalance.i('playTotalMs') / n).clamp(WWBalance.i('playMinMs'), WWBalance.i('playMaxMs')).toInt();
    timer = Timer.periodic(Duration(milliseconds: total ~/ fast), (_) {
      if (!playing || !mounted) return;
      if (step >= n - 1) {
        setState(() => playing = false);
      } else {
        setState(() => step++);
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  List<WWUnit> get u => widget.units;
  String n(int i) => i < u.length ? u[i].name : '羈絆';

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final res = widget.result, hits = res.hits;
    final hp = <int, double>{for (var i = 0; i < u.length; i++) i: u[i].hp};
    final dmg = <int, int>{};
    var total = 0;
    for (var k = 0; k <= step && k < hits.length; k++) {
      final h = hits[k];
      if (h.src < u.length) hp[h.src] = h.srcHP;
      if (h.dst < u.length) hp[h.dst] = h.dstHP;
      if (h.src < widget.teamCount && h.dst >= widget.teamCount && h.dst < widget.teamCount + widget.foeCount) {
        dmg[h.src] = (dmg[h.src] ?? 0) + h.amount;
        total += h.amount;
      }
    }
    final cur = step >= 0 && step < hits.length ? hits[step] : null;
    final shields = cur?.shields ?? res.shields;
    final av = cur?.av ?? res.start;
    final order = av.entries.toList()..sort((a, b) => a.value.compareTo(b.value));
    final prog = (step + 1) / (hits.isEmpty ? 1 : hits.length);
    final bossHp = [for (var i = widget.teamCount; i < widget.teamCount + widget.foeCount; i++) hp[i] ?? 0].fold(0.0, (a, b) => a + b);
    final bossMax = [for (var i = widget.teamCount; i < widget.teamCount + widget.foeCount; i++) u[i].hp].fold(0.0, (a, b) => a + b);

    Widget tok(int i, bool foe) {
      final x = u[i];
      final h = hp[i] ?? x.hp;
      final w = foe ? wwFoeToken(p, x, hp: h, h: 56) : wwToken(p, x, 64, hp: h);
      final ds = cur != null && cur.dst == i && cur.amount > 0;
      return SizedBox(
        height: foe ? 62 : 74,
        child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
          Padding(padding: const EdgeInsets.only(bottom: 8), child: AnimatedScale(scale: cur?.src == i ? 1.12 : 1, duration: const Duration(milliseconds: 120), child: wwShield(p, shields[i] ?? 0, w))),
          if (ds) Positioned(top: -6, child: WWDamageNumber(key: ValueKey('$step$i'), damage: cur.amount, color: foe ? p.accent : Colors.red, crit: cur.crit, lucky: cur.lucky, delay: 0, lastDelay: .4)),
        ]),
      );
    }

    final foes = [for (var i = widget.teamCount; i < widget.teamCount + widget.foeCount; i++) i];
    final team = [for (var i = 0; i < widget.teamCount; i++) i];
    final back = [for (var i = widget.teamCount + widget.foeCount; i < u.length; i++) i];
    Widget grid(List<int> l, bool foe) => LayoutBuilder(builder: (c, cs) {
          final w = (cs.maxWidth - 18) / 4;
          return Wrap(spacing: 6, runSpacing: 6, children: [for (final i in l) SizedBox(width: w, child: tok(i, foe))]);
        });

    final ws = [for (final i in foes) u[i].wave];
    final waves = ws.isEmpty ? 1 : ws.reduce((a, b) => a > b ? a : b) + 1;
    final wave = [for (final i in foes) if ((hp[i] ?? 1) > 0) u[i].wave].fold(waves - 1, (a, b) => a < b ? a : b);
    final rank = dmg.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        Text('進度 ${(prog * 100).round()}%', style: const TextStyle(fontWeight: FontWeight.bold)),
        if (waves > 1) Padding(padding: const EdgeInsets.only(left: 8), child: Text('第 ${wave + 1}／$waves 波', style: TextStyle(fontSize: 12, color: p.sec))),
        const Spacer(),
        Text('本次傷害 $total', style: TextStyle(fontSize: 12, color: p.sec)),
      ]),
      const SizedBox(height: 4),
      ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: bossMax == 0 ? 0 : 1 - bossHp / bossMax, minHeight: 6, color: p.accent, backgroundColor: p.fill)),
      const SizedBox(height: 8),
      SizedBox(
        height: 28,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final e in order.take(10))
            Container(
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: (e.key >= widget.teamCount && e.key < widget.teamCount + widget.foeCount ? Colors.red : p.accent).withValues(alpha: .18), borderRadius: BorderRadius.circular(8)),
              child: Text(n(e.key), style: const TextStyle(fontSize: 11)),
            ),
        ]),
      ),
      const SizedBox(height: 10),
      grid(foes, true),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: SizedBox(
          height: 22,
          child: Center(child: Text(cur == null ? '開戰' : '${cur.note ?? ''}${cur.shift != null ? '  ${cur.shift}' : ''}', style: TextStyle(fontSize: 12, color: p.sec))),
        ),
      ),
      grid(team, false),
      if (back.isNotEmpty) ...[const SizedBox(height: 6), grid(back, false)],
      Row(children: [
        IconButton(onPressed: () => setState(() { if (step >= hits.length - 1) step = -1; playing = !playing; }), icon: Icon(playing ? Icons.pause : Icons.play_arrow)),
        TextButton(onPressed: () { fast = fast == 1 ? 2 : 1; _tick(); setState(() {}); }, child: Text('${fast}×')),
        TextButton(onPressed: () => setState(() { step = hits.length - 1; playing = false; }), child: const Text('跳過')),
        const Spacer(),
        Text('${step + 1}/${hits.length}', style: const TextStyle(fontSize: 11)),
      ]),
      if (!playing && step >= hits.length - 1 && rank.isNotEmpty) ...[
        const Divider(),
        const Text('傷害排行', style: TextStyle(fontWeight: FontWeight.bold)),
        for (final e in rank.take(8))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(children: [
              SizedBox(width: 64, child: Text(n(e.key), overflow: TextOverflow.ellipsis)),
              Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: e.value / rank.first.value, minHeight: 8, color: p.accent, backgroundColor: p.fill))),
              SizedBox(width: 74, child: Text('${e.value}  ${total == 0 ? 0 : e.value * 100 ~/ total}%', textAlign: TextAlign.end, style: const TextStyle(fontSize: 11))),
            ]),
          ),
      ],
    ]);
  }
}
