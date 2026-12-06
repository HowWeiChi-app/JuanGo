// 戰鬥回放：逐下重播，顯示雙方血量、護盾與行動條順序
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'ww_engine.dart';

class WWReplay extends StatefulWidget {
  final WWResult result;
  final List<String> names;
  final List<double> maxHp;
  final int teamCount, foeCount;
  const WWReplay({super.key, required this.result, required this.names, required this.maxHp, required this.teamCount, required this.foeCount});
  @override
  State<WWReplay> createState() => _WWReplayState();
}

class _WWReplayState extends State<WWReplay> {
  int step = -1; // -1 = 開打前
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
    timer = Timer.periodic(Duration(milliseconds: 520 ~/ fast), (_) {
      if (!playing) return;
      if (step >= widget.result.hits.length - 1) {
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

  int _side(int i) => i >= widget.teamCount && i < widget.teamCount + widget.foeCount ? 1 : 0;

  @override
  Widget build(BuildContext context) {
    final res = widget.result, hits = res.hits;
    final hp = <int, double>{for (var i = 0; i < widget.maxHp.length; i++) i: widget.maxHp[i]};
    for (var k = 0; k <= step && k < hits.length; k++) {
      final h = hits[k];
      if (h.src < widget.maxHp.length) hp[h.src] = h.srcHP;
      if (h.dst < widget.maxHp.length) hp[h.dst] = h.dstHP;
    }
    final cur = step >= 0 && step < hits.length ? hits[step] : null;
    final shields = cur?.shields ?? res.shields;
    final av = cur?.av ?? res.start;
    final order = av.entries.toList()..sort((a, b) => a.value.compareTo(b.value));
    String n(int i) => i < widget.names.length ? widget.names[i] : '羈絆';
    Widget row(int i) {
      final mx = widget.maxHp[i], v = (hp[i] ?? mx).clamp(0, mx);
      final dead = v <= 0;
      return Opacity(
        opacity: dead ? .3 : 1,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(children: [
            SizedBox(width: 64, child: Text(n(i), style: TextStyle(fontSize: 12, fontWeight: cur?.src == i ? FontWeight.bold : null), overflow: TextOverflow.ellipsis)),
            Expanded(
              child: Stack(children: [
                LinearProgressIndicator(value: mx == 0 ? 0 : v / mx, minHeight: 8, color: _side(i) == 0 ? Colors.green : Colors.red),
                if ((shields[i] ?? 0) > 0) Positioned.fill(child: Align(alignment: Alignment.centerRight, child: Icon(Icons.shield, size: 9, color: Colors.blueGrey))),
              ]),
            ),
            if (cur?.dst == i && cur!.amount > 0) Padding(padding: const EdgeInsets.only(left: 4), child: Text('-${cur.amount}', style: TextStyle(fontSize: 11, color: cur.crit ? Colors.orange : Colors.red))),
          ]),
        ),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text('行動條', style: Theme.of(context).textTheme.labelSmall),
      SizedBox(
        height: 26,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final e in order.take(10))
            Container(
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: (e.key < widget.maxHp.length && _side(e.key) == 1 ? Colors.red : Colors.green).withValues(alpha: .18), borderRadius: BorderRadius.circular(8)),
              child: Text(n(e.key), style: const TextStyle(fontSize: 11)),
            ),
        ]),
      ),
      const SizedBox(height: 6),
      for (var i = 0; i < widget.teamCount; i++) row(i),
      const Divider(height: 10),
      for (var i = widget.teamCount; i < widget.teamCount + widget.foeCount; i++) row(i),
      if (widget.names.length > widget.teamCount + widget.foeCount) ...[
        const Divider(height: 10),
        for (var i = widget.teamCount + widget.foeCount; i < widget.maxHp.length; i++) row(i),
      ],
      const SizedBox(height: 6),
      SizedBox(
        height: 18,
        child: Text(cur == null ? '開戰' : '${n(cur.src)} → ${n(cur.dst)}${cur.note != null ? '　${cur.note}' : ''}${cur.shift != null ? '　${cur.shift}' : ''}${cur.crit ? '　暴擊' : ''}${cur.lucky ? '　幸運' : ''}', style: const TextStyle(fontSize: 12)),
      ),
      Row(children: [
        IconButton(
            onPressed: () => setState(() {
                  if (step >= hits.length - 1) step = -1;
                  playing = !playing;
                }),
            icon: Icon(playing ? Icons.pause : Icons.play_arrow)),
        TextButton(onPressed: () { fast = fast == 1 ? 3 : 1; _tick(); setState(() {}); }, child: Text('×$fast')),
        TextButton(onPressed: () => setState(() { step = hits.length - 1; playing = false; }), child: const Text('跳到結尾')),
        Text('${step + 1}/${hits.length}', style: const TextStyle(fontSize: 11)),
      ]),
    ]);
  }
}
