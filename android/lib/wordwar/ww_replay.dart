// 戰鬥回放整頁（照 iOS）：回放中看進度、行動條、敵我磚與傷害排行；播完或跳過才出結算
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../theme.dart';
import 'ww_data.dart';
import 'ww_engine.dart';
import 'ww_widgets.dart';

class WWReplayPage extends StatefulWidget {
  final WWResult result;
  final List<WWUnit> units;
  final int teamCount, foeCount;
  final String title;
  const WWReplayPage({super.key, required this.result, required this.units, required this.teamCount, required this.foeCount, required this.title});
  @override
  State<WWReplayPage> createState() => _WWReplayPageState();
}

class _WWReplayPageState extends State<WWReplayPage> {
  int step = -1;
  bool playing = true, done = false;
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
    final ms = n == 0 ? 520 : (WWBalance.i('playTotalMs') / n).clamp(WWBalance.i('playMinMs'), WWBalance.i('playMaxMs')).toInt();
    timer = Timer.periodic(Duration(milliseconds: ms ~/ fast), (_) {
      if (!mounted || done) return;
      if (step >= n - 1) {
        timer?.cancel();
        Timer(const Duration(milliseconds: 700), () { if (mounted) setState(() => done = true); });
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
  List<int> get foes => [for (var i = widget.teamCount; i < widget.teamCount + widget.foeCount; i++) i];
  List<int> get team => [for (var i = 0; i < widget.teamCount; i++) i];
  List<int> get back => [for (var i = widget.teamCount + widget.foeCount; i < u.length; i++) i];

  ({Map<int, double> hp, Map<int, int> dmg, int total}) _state(int upTo) {
    final hits = widget.result.hits;
    final hp = <int, double>{for (var i = 0; i < u.length; i++) i: u[i].hp};
    final dmg = <int, int>{};
    var total = 0;
    for (var k = 0; k <= upTo && k < hits.length; k++) {
      final h = hits[k];
      if (h.src < u.length) hp[h.src] = h.srcHP;
      if (h.dst < u.length) hp[h.dst] = h.dstHP;
      if (h.src < widget.teamCount && h.dst >= widget.teamCount && h.dst < widget.teamCount + widget.foeCount) {
        dmg[h.src] = (dmg[h.src] ?? 0) + h.amount;
        total += h.amount;
      }
    }
    return (hp: hp, dmg: dmg, total: total);
  }

  Widget _rank(Palette p, Map<int, int> dmg, int total) {
    final rank = dmg.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final names = [for (final i in team) i];
    final rows = <MapEntry<int, int>>[
      for (final e in rank) e,
      for (final i in names) if (!dmg.containsKey(i)) MapEntry(i, 0),
    ];
    final top = rows.isEmpty || rows.first.value == 0 ? 1 : rows.first.value;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('傷害排行', style: TextStyle(fontSize: 13, color: p.sec)),
      const SizedBox(height: 6),
      for (final e in rows.take(10))
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            SizedBox(width: 92, child: Text(n(e.key), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15))),
            Expanded(child: Align(alignment: Alignment.centerLeft, child: FractionallySizedBox(widthFactor: e.value / top, child: Container(height: 8, decoration: BoxDecoration(color: p.hsnuSky, borderRadius: BorderRadius.circular(4)))))),
            SizedBox(width: 74, child: Text('${e.value}'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ','), textAlign: TextAlign.end, style: const TextStyle(fontSize: 14))),
            SizedBox(width: 48, child: Text('${total == 0 ? 0 : e.value * 100 ~/ total}%', textAlign: TextAlign.end, style: TextStyle(fontSize: 14, color: p.sec))),
          ]),
        ),
    ]);
  }

  Widget _pill(Palette p, String t, VoidCallback f) => GestureDetector(
        onTap: f,
        child: Container(padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14), decoration: BoxDecoration(color: p.fill, borderRadius: BorderRadius.circular(30)), child: Text(t, style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: p.accent))),
      );

  Widget _header(Palette p) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
        child: Row(children: [
          IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
          Expanded(child: Center(child: Text('字庫戰爭', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)))),
          const SizedBox(width: 48),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Scaffold(backgroundColor: p.bg, body: SafeArea(child: Column(children: [_header(p), Expanded(child: done ? _settle(p) : _battle(p))])));
  }

  // ───── 回放中 ─────
  Widget _battle(Palette p) {
    final res = widget.result, hits = res.hits;
    final st = _state(step);
    final cur = step >= 0 && step < hits.length ? hits[step] : null;
    final shields = cur?.shields ?? res.shields;
    final av = cur?.av ?? res.start;
    final order = av.entries.toList()..sort((a, b) => a.value.compareTo(b.value));
    final bossMax = [for (final i in foes) u[i].hp].fold(0.0, (a, b) => a + b);
    final bossHp = [for (final i in foes) st.hp[i] ?? 0].fold(0.0, (a, b) => a + b);
    final prog = bossMax == 0 ? 0 : ((1 - bossHp / bossMax) * 100).round();
    Widget tok(int i, bool foe) {
      final x = u[i];
      final h = st.hp[i] ?? x.hp;
      final w = foe ? wwFoeToken(p, x, hp: h, h: 62) : wwToken(p, x, 70, hp: h);
      final hit = cur != null && cur.dst == i && cur.amount > 0;
      return SizedBox(
        width: foe ? 88 : 92,
        height: 82,
        child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
          AnimatedScale(scale: cur?.src == i ? 1.12 : 1, duration: const Duration(milliseconds: 120), child: wwShield(p, shields[i] ?? 0, w)),
          if (hit) Positioned(top: -10, child: WWDamageNumber(key: ValueKey('$step$i'), damage: cur.amount, color: foe ? p.hsnuSky : p.accent, crit: cur.crit, lucky: cur.lucky, delay: 0, lastDelay: .5)),
        ]),
      );
    }

    Widget row(List<int> l, bool foe) => Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 6, children: [for (final i in l) tok(i, foe)]);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        child: Row(children: [
          Text('進度 $prog%', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: p.ink)),
          const Spacer(),
          Text('本次傷害 ${st.total}', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: p.accent)),
        ]),
      ),
      Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 8), child: ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: prog / 100, minHeight: 5, color: p.accent, backgroundColor: p.fill))),
      SizedBox(
        height: 56,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
          for (final (k, e) in order.take(8).indexed)
            Container(
              width: 58,
              margin: const EdgeInsets.only(right: 6),
              decoration: BoxDecoration(
                color: (e.key >= widget.teamCount && e.key < widget.teamCount + widget.foeCount ? Colors.red : p.accent).withValues(alpha: .22),
                borderRadius: BorderRadius.circular(10),
                border: k == 0 ? Border.all(color: p.knowGreen, width: 2) : null,
              ),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(n(e.key), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                Text('${e.value.round()}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
              ]),
            ),
        ]),
      ),
      const Spacer(),
      row(foes, true),
      SizedBox(height: 26, child: Center(child: Text(cur == null ? '開戰' : (cur.note ?? ''), style: TextStyle(fontSize: 13, color: p.sec)))),
      row(team, false),
      if (back.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: row(back, false)),
      const Spacer(),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: _rank(p, st.dmg, st.total)),
      const SizedBox(height: 14),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        _pill(p, '${fast}x', () { fast = fast == 1 ? 2 : 1; _tick(); setState(() {}); }),
        const SizedBox(width: 12),
        _pill(p, '跳過', () => setState(() { timer?.cancel(); step = hits.length - 1; done = true; })),
        const SizedBox(width: 12),
        _pill(p, '詳情', () => _detail(p)),
      ]),
      const SizedBox(height: 22),
    ]);
  }

  // ───── 結算 ─────
  Widget _settle(Palette p) {
    final r = widget.result;
    final st = _state(r.hits.length - 1);
    final col = r.win ? p.accent : Colors.red;
    final sum = r.income.fold(0, (a, b) => a + b.$2);
    Widget card(List<Widget> kids) => Container(width: double.infinity, margin: const EdgeInsets.only(bottom: 14), padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(Radii.section)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: kids));
    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 20, 16, 0), children: [
          Center(child: Text(r.win ? '挑戰成功' : '挑戰失敗', style: TextStyle(fontSize: 46, fontWeight: FontWeight.bold, color: col))),
          const SizedBox(height: 20),
          Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Column(children: [
              Row(children: [Icon(Icons.favorite, color: p.againPink, size: 34), const SizedBox(width: 8), Text('${r.health}', style: TextStyle(fontSize: 34, fontWeight: FontWeight.bold, color: p.againPink))]),
              Text(r.healthChange == 0 ? '±0' : '${r.healthChange > 0 ? '+' : ''}${r.healthChange}', style: TextStyle(fontSize: 14, color: p.sec)),
            ]),
            const SizedBox(width: 44),
            Column(children: [
              Text('Lv.${r.level}', style: TextStyle(fontSize: 34, fontWeight: FontWeight.bold, color: p.hsnuSky)),
              Text('商店等級', style: TextStyle(fontSize: 14, color: p.sec)),
            ]),
          ]),
          const SizedBox(height: 22),
          card([
            Row(children: [const Text('金幣收入總覽', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)), const Spacer(), const Icon(Icons.monetization_on, size: 22, color: Color(0xFFE0A100)), const SizedBox(width: 6), Text('$sum', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))]),
            for (final i in r.income) ...[
              Divider(height: 20, color: p.separator),
              Row(children: [Text(i.$1, style: const TextStyle(fontSize: 16)), const Spacer(), const Icon(Icons.monetization_on, size: 20, color: Color(0xFFE0A100)), const SizedBox(width: 6), Text('${i.$2}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))]),
            ],
          ]),
          card([_rank(p, st.dmg, st.total)]),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 22),
        child: SizedBox(width: double.infinity, height: 56, child: FilledButton(style: FilledButton.styleFrom(backgroundColor: p.accent, foregroundColor: p.onAccent, shape: const StadiumBorder()), onPressed: () => Navigator.pop(context), child: const Text('繼續挑戰', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)))),
      ),
    ]);
  }

  void _detail(Palette p) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (_) => ListView(padding: const EdgeInsets.all(16), children: [
          Text(widget.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('我方', style: TextStyle(fontWeight: FontWeight.bold)),
          for (final x in u.take(widget.teamCount)) Text('${x.name}${'★' * x.star}　HP ${x.hp.round()}　ATK ${x.atk.round()}'),
          const SizedBox(height: 8),
          const Text('敵人', style: TextStyle(fontWeight: FontWeight.bold)),
          for (final x in u.skip(widget.teamCount).take(widget.foeCount)) Text('第 ${x.wave + 1} 波　HP ${x.hp.round()}　ATK ${x.atk.round()}${x.weak != null ? '　弱 ${x.weak}／強 ${x.eager}' : ''}'),
          if (widget.result.traits.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text('羈絆', style: TextStyle(fontWeight: FontWeight.bold)),
            for (final t in widget.result.traits) Text('${t.$1}　${t.$2}'),
          ],
        ]),
      );
}
