// 戰鬥回放整頁（照 iOS）：回放中看進度、行動條、敵我磚與傷害排行；播完或跳過才出結算
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../theme.dart';
import 'ww_data.dart';
import 'ww_engine.dart';
import 'ww_widgets.dart';

const _heart = Color(0xFFFF2D55);
const _lv = Color(0xFF16B9E6);

class WWReplayInfo {
  final int health, gold, level;
  final List<String> affixes, strategies;
  final Map<String, List<String>> gear;
  const WWReplayInfo({required this.health, required this.gold, required this.level, required this.affixes, required this.strategies, required this.gear});
}

class WWReplayPage extends StatefulWidget {
  final WWResult result;
  final List<WWUnit> units;
  final int teamCount, foeCount;
  final String title;
  final WWReplayInfo info;
  const WWReplayPage({super.key, required this.result, required this.units, required this.teamCount, required this.foeCount, required this.title, required this.info});
  @override
  State<WWReplayPage> createState() => _WWReplayPageState();
}

class _WWReplayPageState extends State<WWReplayPage> {
  int step = 0; // 已播幾段（和 iOS 一樣，一次進一整個回合）
  bool done = false;
  int fast = 1;
  int inserted = -1;
  Timer? timer;

  List<WWHit> get hits => widget.result.hits;

  @override
  void initState() {
    super.initState();
    _run();
  }

  List<WWHit> get current {
    if (step <= 0) return const [];
    final t = hits[step - 1].turn;
    return [for (var k = 0; k < step; k++) if (hits[k].turn == t) hits[k]];
  }

  void _run() async {
    final turns = hits.map((h) => h.turn).toSet().length;
    final base = (WWBalance.i('playTotalMs') ~/ (turns == 0 ? 1 : turns) - 100).clamp(WWBalance.i('playMinMs'), WWBalance.i('playMaxMs')).toInt();
    final each = WWBalance.i('playExtraMs');
    while (mounted && !done && step < hits.length) {
      final extra = current.length.clamp(0, 8);
      final ms = (base + extra * each) / (fast == 2 ? WWBalance.v('playFast') : 1);
      await Future.delayed(Duration(milliseconds: ms.round()));
      if (!mounted || done || step >= hits.length) return;
      final t = hits[step].turn;
      while (step < hits.length && hits[step].turn == t) {
        step++;
      }
      setState(() {});
      if (step > 0 && hits[step - 1].queued != null) {
        await Future.delayed(Duration(milliseconds: fast == 2 ? 120 : 250));
        if (mounted) setState(() => inserted = step);
      }
    }
    if (mounted && !done) {
      await Future.delayed(const Duration(milliseconds: 800));
      if (mounted) setState(() => done = true);
    }
  }

  @override
  void dispose() {
    done = true;
    super.dispose();
  }

  List<WWUnit> get u => widget.units;
  List<(String, String)> get traits => widget.result.traits;
  String n(int i) => i < u.length ? u[i].name : (i - u.length < traits.length ? traits[i - u.length].$1 : '羈絆');
  List<int> get foes => [for (var i = widget.teamCount; i < widget.teamCount + widget.foeCount; i++) i];
  List<int> get team => [for (var i = 0; i < widget.teamCount; i++) i];
  List<int> get back => [for (var i = widget.teamCount + widget.foeCount; i < u.length; i++) i];
  bool isFoe(int i) => i >= widget.teamCount && i < widget.teamCount + widget.foeCount;

  ({Map<int, double> hp, Map<int, int> dmg, int total}) _state(int upTo) {
    final hp = <int, double>{for (var i = 0; i < u.length; i++) i: u[i].hp};
    final dmg = <int, int>{};
    var total = 0;
    for (var k = 0; k < upTo && k < hits.length; k++) {
      final h = hits[k];
      if (h.src < u.length) hp[h.src] = h.srcHP;
      if (h.dst < u.length) hp[h.dst] = h.dstHP;
      if (h.src < widget.teamCount && isFoe(h.dst)) {
        dmg[h.src] = (dmg[h.src] ?? 0) + h.amount;
        total += h.amount;
      }
    }
    return (hp: hp, dmg: dmg, total: total);
  }

  Widget _rank(Palette p, Map<int, int> dmg, int total, {bool title = true}) {
    final rank = dmg.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final names = [for (final i in team) i];
    final rows = <MapEntry<int, int>>[
      for (final e in rank) e,
      for (final i in names) if (!dmg.containsKey(i)) MapEntry(i, 0),
    ];
    final top = rows.isEmpty || rows.first.value == 0 ? 1 : rows.first.value;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (title) ...[Text('傷害排行', style: TextStyle(fontSize: 13, color: p.sec)), const SizedBox(height: 6)],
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
  Color _fighterColor(Palette p, int i) {
    if (i >= u.length) {
      final t = i - u.length;
      return t < traits.length ? wwPosColor(p, traits[t].$2) : p.accent;
    }
    return isFoe(i) ? Colors.red : wwCost(p, u[i].level ?? 1);
  }

  /// 接下來依序誰出手：照行動值和速度往後推
  List<({String id, int unit, double av})> _upcoming(Map<int, double> gauge0) {
    final gauge = {...gauge0};
    final out = <({String id, int unit, double av})>[];
    final taken = <int, int>{};
    var turn = -1;
    for (var k = 0; k < step; k++) {
      final h = hits[k];
      if (h.turn != turn) {
        turn = h.turn;
        if (h.note != '大招' && h.note != '連擊') taken[h.src] = (taken[h.src] ?? 0) + 1;
      }
    }
    final bs = widget.teamCount + widget.foeCount;
    while (out.length < 8 && gauge.isNotEmpty) {
      final i = gauge.keys.reduce((a, b) {
        final x = gauge[a]!, y = gauge[b]!;
        return x < y || (x == y && a < b) ? a : b;
      });
      out.add((id: '$i-${taken[i] ?? 0}', unit: i, av: gauge[i]!));
      taken[i] = (taken[i] ?? 0) + 1;
      if (i >= bs && i < bs + back.length) {
        gauge.remove(i);
      } else {
        gauge[i] = gauge[i]! + 10000 / (widget.result.speed[i] ?? 100);
      }
    }
    return out;
  }

  Widget _timeline(Palette p) {
    final res = widget.result;
    final shown = step > 0 ? hits[step - 1] : null;
    final now = shown?.clock ?? 0;
    final next = _upcoming(shown?.av ?? res.start);
    if (inserted == step && shown?.queued != null) next.insert(0, (id: 'x-$step', unit: shown!.queued!, av: 0));
    final timed = res.limit < WWBattle.noLimit;
    final left = ((shown?.limit ?? res.limit) - now).clamp(0, 1e9).ceil();
    final cycles = left <= 1 ? 0 : (left - 1) ~/ 100;
    final visible = next.take(timed ? 6 : 7).toList();
    var cut = visible.indexWhere((e) => e.av.ceil() > left - cycles * 100);
    if (cut < 0) cut = visible.length;
    Widget chip(({String id, int unit, double av}) e, bool first, {double alpha = 1}) {
      final moves = [for (final h in current) if (h.dst == e.unit) ...[if (h.shift ?? h.note case final String m) m]];
      final late = moves.contains('延後');
      final early = moves.any((m) => m == '提前' || m == '立刻行動' || m.startsWith('拉條'));
      final col = _fighterColor(p, e.unit);
      return Opacity(
        opacity: alpha,
        child: Container(
          height: 44,
          decoration: BoxDecoration(color: col.withValues(alpha: first ? .6 : .2), borderRadius: BorderRadius.circular(6), border: late || early ? Border.all(color: late ? Colors.red : Colors.green, width: 2) : null),
          child: Stack(children: [
            Center(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(n(e.unit), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                Text(e.id.startsWith('x') ? (shown?.queuedNote ?? '') : '${e.av.ceil()}', maxLines: 1, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
              ]),
            ),
            if (late || early) Positioned(top: 0, right: 1, child: Icon(late ? Icons.keyboard_double_arrow_right : Icons.keyboard_double_arrow_left, size: 12, color: late ? Colors.red : Colors.green)),
          ]),
        ),
      );
    }

    final timer = Container(
      height: 44,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: p.accent, width: 2)),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.timer_outlined, size: 12),
        Text('$cycles+${left - cycles * 100}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
      ]),
    );
    final kids = <Widget>[
      for (final e in visible.take(cut)) Expanded(child: chip(e, e.id == next.first.id)),
      if (timed) Expanded(child: timer),
      for (final e in visible.skip(cut)) Expanded(child: chip(e, e.id == next.first.id, alpha: cycles == 0 ? .4 : 1)),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(children: [for (final (i, k) in kids.indexed) ...[if (i > 0) const SizedBox(width: 2), k]]),
    );
  }

  static const _dx = [-22.0, 18.0, -4.0, 30.0, -30.0, 6.0, 22.0, -14.0];
  static const _dy = [-6.0, 8.0, 18.0, -16.0, 12.0, -24.0, 26.0, 0.0];

  Widget _battle(Palette p) {
    final res = widget.result;
    final st = _state(step);
    final cur = current;
    final shields = step > 0 ? hits[step - 1].shields : res.shields;
    final en = step > 0 ? hits[step - 1].energy : const <int, double>{};
    final bossMax = [for (final i in foes) u[i].hp].fold(0.0, (a, b) => a + b);
    final bossHp = [for (final i in foes) st.hp[i] ?? 0].fold(0.0, (a, b) => a + b);
    final prog = bossMax == 0 ? 0 : ((1 - bossHp / bossMax) * 100).round();
    final lastW = foes.map((i) => u[i].wave).fold(0, (a, b) => a > b ? a : b);
    final wave = foes.where((i) => (st.hp[i] ?? 0) > 0).map((i) => u[i].wave).fold(lastW, (a, b) => a < b ? a : b);
    final cell = ((MediaQuery.of(context).size.width - 32 - 18) / 4).floorToDouble().clamp(40.0, 92.0);

    String? noteOf(int i) {
      final own = cur.isNotEmpty && cur.first.src == i && (cur.first.note == '大招' || cur.first.note == '連擊') ? cur.first.note : null;
      if (own != null) return own;
      final hs = cur.where((h) => h.dst == i);
      bool skip(String x) => x == '大招' || x == '連擊' || x == '立刻行動' || x.startsWith('拉條');
      for (final h in hs) {
        if (h.note != null && !skip(h.note!)) return h.note;
      }
      for (final h in hs) {
        if (h.shift != null && !skip(h.shift!) && h.shift != '延後' && h.shift != '提前') return h.shift;
      }
      return null;
    }

    Widget tok(int i, bool foe) {
      final x = u[i];
      final h = st.hp[i] ?? x.hp;
      final w = foe ? wwFoeToken(p, x, hp: h, h: 62) : wwToken(p, x, 70, hp: h);
      return SizedBox(
        width: cell,
        height: 82,
        child: AnimatedScale(
          scale: cur.isNotEmpty && cur.first.src == i ? 1.12 : 1,
          duration: const Duration(milliseconds: 150),
          child: Stack(alignment: Alignment.bottomCenter, children: [
            Padding(padding: const EdgeInsets.only(bottom: 8), child: wwShield(p, shields[i] ?? 0, w)),
            if (!foe && (en[i] ?? 0) > 0) Positioned(left: 14, right: 14, bottom: 10, child: ClipRRect(borderRadius: BorderRadius.circular(2), child: LinearProgressIndicator(value: (en[i] ?? 0).clamp(0.0, 1.0), minHeight: 3, color: (en[i] ?? 0) >= 1 ? Colors.orange : p.hsnuSky, backgroundColor: p.fill))),
          ]),
        ),
      );
    }

    // 數字與備註放在最上層，和磚同一個版面，才不會被隔壁的磚蓋住
    Widget over(int i, bool foe) {
      final hs = cur.where((h) => h.dst == i).toList();
      final parts = foe
          ? [for (final h in hs) if (h.amount > 0) (h.amount, p.hsnuSky, h.crit, h.lucky)]
          : (hs.isEmpty || hs.fold(0, (a, h) => a + h.amount) == 0 ? <(int, Color, bool, bool)>[] : [(hs.fold(0, (a, h) => a + h.amount), Colors.red, false, false)]);
      final note = noteOf(i);
      final last = parts.isEmpty ? 0.0 : (parts.length - 1) * .09;
      return SizedBox(
        width: cell,
        height: 82,
        child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
          for (final (k, e) in parts.indexed)
            Transform.translate(
              offset: parts.length == 1 ? Offset.zero : Offset(_dx[k % 8], _dy[k % 8] - 4),
              child: WWDamageNumber(key: ValueKey('$step-$i-$k'), damage: e.$1, color: e.$2, crit: e.$3, lucky: e.$4, delay: k * .09, lastDelay: last),
            ),
          if (note != null)
            Positioned(top: -10, child: Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(12)), child: Text(note, softWrap: false, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: p.onAccent)))),
        ]),
      );
    }

    Widget grid(List<int> l, bool foe, Widget Function(int, bool) f) => Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [for (final i in l) f(i, foe)]);
    Widget board(Widget Function(int, bool) f, {bool numbers = false}) => Column(mainAxisSize: MainAxisSize.min, children: [
          grid(foes, true, f),
          SizedBox(height: 26, child: numbers || cur.isEmpty && step > 0 ? null : Center(child: Text(step == 0 ? '開戰' : '', style: TextStyle(fontSize: 13, color: p.sec)))),
          grid(team, false, f),
          if (back.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: grid(back, false, f)),
        ]);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        child: Row(children: [
          Text('進度 $prog%', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: p.ink)),
          if (lastW > 0) Padding(padding: const EdgeInsets.only(left: 8), child: Text('第 ${wave + 1}／${lastW + 1} 波', style: TextStyle(fontSize: 12, color: p.sec))),
          const Spacer(),
          Text('本次傷害 ${st.total}', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: p.accent)),
        ]),
      ),
      Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 8), child: ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: prog / 100, minHeight: 5, color: p.accent, backgroundColor: p.fill))),
      _timeline(p),
      const Spacer(),
      Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
        board(tok),
        Positioned.fill(child: IgnorePointer(child: board(over, numbers: true))),
      ]),
      const Spacer(),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: _rank(p, st.dmg, st.total)),
      const SizedBox(height: 14),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        _pill(p, '${fast}x', () => setState(() => fast = fast == 1 ? 2 : 1)),
        const SizedBox(width: 12),
        _pill(p, '跳過', () => setState(() { step = hits.length; done = true; })),
        const SizedBox(width: 12),
        _pill(p, '詳情', () => _detail(p)),
      ]),
      const SizedBox(height: 22),
    ]);
  }

  // ───── 結算 ─────
  Widget _settle(Palette p) {
    final r = widget.result;
    final st = _state(r.hits.length);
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
              Row(children: [const Icon(Icons.favorite, color: _heart, size: 34), const SizedBox(width: 8), Text('${r.health}', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.bold, color: _heart))]),
              Text(r.healthChange == 0 ? '±0' : '${r.healthChange > 0 ? '+' : ''}${r.healthChange}', style: TextStyle(fontSize: 14, color: p.sec)),
            ]),
            const SizedBox(width: 44),
            Column(children: [
              Text('Lv.${r.level}', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.bold, color: _lv)),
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

  void _detail(Palette p) {
    final st = _state(step);
    String posLine(WWUnit x) => '${wwPosName[x.pos] ?? '他'}詞${(x.extra ?? []).map((e) => '＋${wwPosName[e] ?? ''}').join()}${x.puller == true ? '・拉條手' : ''}';
    Widget head(String t) => Padding(padding: const EdgeInsets.only(top: 16, bottom: 6), child: Text(t, style: TextStyle(fontSize: 13, color: p.sec)));
    Widget lineup(String name, List<int> ids) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          head(name),
          for (final i in ids)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text(u[i].name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  const SizedBox(width: 6),
                  Text('★' * u[i].star, style: const TextStyle(fontSize: 12, color: Colors.orange)),
                  const Spacer(),
                  Text(posLine(u[i]), style: TextStyle(color: wwPosColor(p, u[i].pos))),
                ]),
                Text('攻 ${u[i].atk.round()}　血 ${u[i].hp.round()}　速 ${u[i].spd.round()}', style: TextStyle(fontSize: 12, color: p.sec)),
                if ((widget.info.gear[u[i].name] ?? []).isNotEmpty) Text('裝備：${widget.info.gear[u[i].name]!.join('、')}', style: const TextStyle(fontSize: 12)),
              ]),
            ),
        ]);
    final inf = widget.info;
    final wave = foes.where((i) => (st.hp[i] ?? 0) > 0).map((i) => u[i].wave).fold(1 << 30, (a, b) => a < b ? a : b);
    final curWave = wave == 1 << 30 ? 0 : wave;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (c) => SizedBox(
        height: MediaQuery.of(c).size.height * .86,
        child: Column(children: [
          Padding(padding: const EdgeInsets.fromLTRB(16, 8, 8, 0), child: Row(children: [const Expanded(child: Text('戰鬥詳情', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold))), TextButton(onPressed: () => Navigator.pop(c), child: const Text('繼續'))])),
          Expanded(
            child: ListView(padding: const EdgeInsets.symmetric(horizontal: 16), children: [
              head(widget.title),
              for (final r in [('生命', '${inf.health}'), ('金幣', '${inf.gold}'), ('商店等級', 'Lv.${inf.level}')]) Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(children: [Text(r.$1), const Spacer(), Text(r.$2)])),
              for (final a in inf.affixes) Text(a, style: const TextStyle(color: Colors.orange)),
              lineup('場上', team),
              if (back.isNotEmpty) lineup('後台', back),
              if (traits.isNotEmpty) ...[
                head('羈絆'),
                for (final t in traits)
                  Builder(builder: (_) {
                    final cnt = [...team, ...back].where((i) => u[i].counts(t.$2)).length;
                    final fx = wwEffects(t.$2);
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${t.$1} $cnt', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: wwPosColor(p, t.$2))),
                        Text(fx[((cnt ~/ 2).clamp(1, 3)) - 1], style: TextStyle(fontSize: 12, color: p.sec)),
                      ]),
                    );
                  }),
              ],
              head('傷害分布'),
              _rank(p, st.dmg, st.total, title: false),
              head('敵人'),
              for (final i in foes.where((i) => u[i].wave == curWave))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    Text('${u[i].name}　${(st.hp[i] ?? 0).clamp(0, 1e12).round()}／${u[i].hp.round()}'),
                    const Spacer(),
                    if (u[i].weak != null) Text('怕${wwPosName[u[i].weak] ?? ''}詞・${wwPosName[u[i].eager ?? ''] ?? ''}詞提前', style: TextStyle(fontSize: 12, color: p.sec)),
                  ]),
                ),
              if (inf.strategies.isNotEmpty) ...[head('投資策略'), for (final s in inf.strategies) Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text(s))],
              const SizedBox(height: 24),
            ]),
          ),
        ]),
      ),
    );
  }
}
