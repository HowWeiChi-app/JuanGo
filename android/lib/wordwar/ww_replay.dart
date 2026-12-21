// 戰鬥回放整頁（照 iOS WWReplayView）：回放中看進度、行動條、敵我磚與傷害排行；播完或跳過才出結算
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ink.dart';
import '../theme.dart';
import '../widgets.dart';
import 'ww_data.dart';
import 'ww_engine.dart';
import 'ww_widgets.dart';
import '../squircle.dart';
import '../sf_icons.dart';

const _heart = Color(0xFFFF2D55);
const _lv = Color(0xFF16B9E6);

class WWReplayInfo {
  final int health, gold, level;
  final List<String> affixes, strategies;
  final Map<String, List<String>> gear;
  const WWReplayInfo({
    required this.health,
    required this.gold,
    required this.level,
    required this.affixes,
    required this.strategies,
    required this.gear,
  });
}

class WWReplayPage extends StatefulWidget {
  final WWResult result;
  final List<WWUnit> units;
  final int teamCount, foeCount;
  final String title;
  final WWReplayInfo info;
  const WWReplayPage({
    super.key,
    required this.result,
    required this.units,
    required this.teamCount,
    required this.foeCount,
    required this.title,
    required this.info,
  });
  @override
  State<WWReplayPage> createState() => _WWReplayPageState();
}

class _WWReplayPageState extends State<WWReplayPage> {
  int step = 0; // 已播幾段（和 iOS 一樣，一次進一整個回合）
  bool done = false;
  bool paused = false; // 看詳情時暫停（照 iOS）
  int fast = 1; // 1× 或 2×，記在本機（照 iOS 的 wordwarFast）
  int inserted = -1;

  List<WWHit> get hits => widget.result.hits;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (mounted && prefs.getBool('wordwarFast') == true) {
        setState(() => fast = 2);
      }
    });
    _run();
  }

  List<WWHit> get current {
    if (step <= 0) return const [];
    final t = hits[step - 1].turn;
    return [
      for (var k = 0; k < step; k++)
        if (hits[k].turn == t) hits[k],
    ];
  }

  void _run() async {
    final turns = hits.map((h) => h.turn).toSet().length;
    final base = (WWBalance.i('playTotalMs') ~/ (turns == 0 ? 1 : turns) - 100)
        .clamp(WWBalance.i('playMinMs'), WWBalance.i('playMaxMs'))
        .toInt();
    final each = WWBalance.i('playExtraMs');
    while (mounted && !done && step < hits.length) {
      // 段數多的回合停久一點，讓最後一段看得到
      final extra = current.length.clamp(0, 8);
      final ms =
          (base + extra * each) / (fast == 2 ? WWBalance.v('playFast') : 1);
      await Future.delayed(Duration(milliseconds: ms.round()));
      // 看詳情時暫停（照 iOS）
      while (mounted && !done && paused) {
        await Future.delayed(const Duration(milliseconds: 200));
      }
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
    if (mounted && !done) _finishSoon();
  }

  /// 打完（或跳過）後停一秒才出結算（照 iOS：整場打完後 sleep 1 秒）
  void _finishSoon() async {
    await Future.delayed(const Duration(seconds: 1));
    if (mounted && !done) setState(() => done = true);
  }

  void _skip() {
    setState(() => step = hits.length);
    _finishSoon();
  }

  void _toggleFast() {
    setState(() => fast = fast == 1 ? 2 : 1);
    SharedPreferences.getInstance().then(
      (prefs) => prefs.setBool('wordwarFast', fast == 2),
    );
  }

  @override
  void dispose() {
    done = true;
    super.dispose();
  }

  List<WWUnit> get u => widget.units;
  List<(String, String)> get traits => widget.result.traits;
  String n(int i) => i < u.length
      ? u[i].name
      : (i - u.length < traits.length ? traits[i - u.length].$1 : '羈絆');
  List<int> get foes => [
    for (var i = widget.teamCount; i < widget.teamCount + widget.foeCount; i++)
      i,
  ];
  List<int> get team => [for (var i = 0; i < widget.teamCount; i++) i];
  List<int> get back => [
    for (var i = widget.teamCount + widget.foeCount; i < u.length; i++) i,
  ];
  bool isFoe(int i) =>
      i >= widget.teamCount && i < widget.teamCount + widget.foeCount;

  /// 這一刻每個單位的血量（照 iOS 的 now）
  Map<int, double> _hpAt(int upTo) {
    final hp = <int, double>{for (var i = 0; i < u.length; i++) i: u[i].hp};
    for (var k = 0; k < upTo && k < hits.length; k++) {
      final h = hits[k];
      if (h.src < u.length) hp[h.src] = h.srcHP;
      if (h.dst < u.length) hp[h.dst] = h.dstHP;
    }
    return hp;
  }

  int _lastWave() => foes.isEmpty
      ? 0
      : foes.map((i) => u[i].wave).reduce((a, b) => a > b ? a : b);

  /// 目前第幾波：上一波打完才換（照 iOS）
  int _waveAt(Map<int, double> hp) {
    final alive = foes
        .where((i) => (hp[i] ?? 0) > 0)
        .map((i) => u[i].wave)
        .toList();
    return alive.isEmpty ? _lastWave() : alive.reduce((a, b) => a < b ? a : b);
  }

  /// 進度（照 iOS）：有頭目看頭目血量，沒有就數打倒幾個
  ({String label, double value}) _progressAt(Map<int, double> hp) {
    final bossIdx = foes.where((i) => u[i].name == '頭目').toList();
    final boss = bossIdx.isEmpty ? null : bossIdx.first;
    final killed = foes.where((i) => (hp[i] ?? 0) <= 0).length;
    double value;
    if (boss != null) {
      final bossHp = (hp[boss] ?? 0).toDouble();
      value = 1 - (bossHp < 0 ? 0.0 : bossHp) / u[boss].hp;
    } else {
      value = killed / (foes.isEmpty ? 1 : foes.length);
    }
    final v = value.clamp(0.0, 1.0).toDouble();
    return (
      label: '${boss != null ? '頭目' : '進度'} ${(v * 100).toInt()}%',
      value: v,
    );
  }

  /// 這一次行動打出的傷害（照 iOS：不算敵人打我們的，外加反傷）
  int get _dealt {
    var sum = 0;
    for (final h in current) {
      if (!isFoe(h.src)) sum += h.amount;
      sum += h.reflected;
    }
    return sum;
  }

  /// 傷害統計（照 iOS ranking）：我方（含後台）的每個單位，外加有傷害的羈絆（反傷算名詞羈絆）
  List<int> _totals(int upTo) {
    final base = u.length;
    final total = List<int>.filled(base + traits.length, 0);
    final noun = traits.indexWhere((t) => t.$2 == 'n');
    for (var k = 0; k < upTo && k < hits.length; k++) {
      final h = hits[k];
      total[h.src] += h.amount;
      if (noun >= 0) total[base + noun] += h.reflected;
    }
    return total;
  }

  /// 傷害顏色看詞性（照 iOS color(of:)）：敵人一律紅
  Color _dmgColor(Palette p, int i) {
    if (i >= u.length) return wwPosColor(p, traits[i - u.length].$2);
    return isFoe(i) ? Colors.red : wwPosColor(p, u[i].pos);
  }

  Widget _rankBody(Palette p, int upTo) {
    final total = _totals(upTo);
    final base = u.length;
    final rows = [
      ...team,
      ...back,
      for (var t = 0; t < traits.length; t++)
        if (total[base + t] > 0) base + t,
    ];
    final sum = rows.fold<int>(0, (a, i) => a + total[i]);
    final top = rows.fold<int>(1, (a, i) => total[i] > a ? total[i] : a);
    final sorted = [...rows]
      ..sort((a, b) {
        final c = total[b].compareTo(total[a]);
        return c != 0 ? c : a.compareTo(b);
      });
    final cap = TextStyle(fontSize: 12, color: p.ink);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '傷害排行',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: p.sec,
          ),
        ),
        const SizedBox(height: 4),
        for (final i in sorted)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                SizedBox(
                  width: 90,
                  child: Text(
                    n(i),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: cap,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: total[i] / top,
                      child: Container(
                        height: 6,
                        decoration: BoxDecoration(
                          color: _dmgColor(p, i),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 64,
                  child: Text(
                    '${total[i]}',
                    textAlign: TextAlign.end,
                    style: cap,
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 36,
                  child: Text(
                    '${total[i] * 100 ~/ (sum < 1 ? 1 : sum)}%',
                    textAlign: TextAlign.end,
                    style: TextStyle(fontSize: 12, color: p.sec),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _pill(Palette p, String t, VoidCallback f) => PillButton(
    height: 36,
    fill: p.card,
    fg: p.accent,
    onTap: f,
    child: Text(
      t,
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: p.accent,
      ),
    ),
  );

  Widget _header(Palette p) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
    child: Row(
      children: [
        CircleBtn(
          icon: SFIcons.xmark,
          label: '離開',
          onTap: () => Navigator.pop(context),
        ),
        const Expanded(
          child: Center(
            child: Text(
              '字庫戰爭',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ),
        ),
        const SizedBox(width: 48),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: Column(
          children: [
            _header(p),
            Expanded(child: done ? _settle(p) : _battle(p)),
          ],
        ),
      ),
    );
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
        if (h.note != '大招' && h.note != '連擊') {
          taken[h.src] = (taken[h.src] ?? 0) + 1;
        }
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
    if (inserted == step && shown?.queued != null) {
      next.insert(0, (id: 'x-$step', unit: shown!.queued!, av: 0));
    }
    final timed = res.limit < WWBattle.noLimit;
    final left = ((shown?.limit ?? res.limit) - now).clamp(0, 1e9).ceil();
    final cycles = left <= 1 ? 0 : (left - 1) ~/ 100;
    final visible = next.take(timed ? 6 : 7).toList();
    var cut = visible.indexWhere((e) => e.av.ceil() > left - cycles * 100);
    if (cut < 0) cut = visible.length;
    Widget chip(
      ({String id, int unit, double av}) e,
      bool first, {
      double alpha = 1,
    }) {
      final moves = [
        for (final h in current)
          if (h.dst == e.unit) ...[
            if (h.shift ?? h.note case final String m) m,
          ],
      ];
      final late = moves.contains('延後');
      final early = moves.any(
        (m) => m == '提前' || m == '立刻行動' || m.startsWith('拉條'),
      );
      final col = _fighterColor(p, e.unit);
      return Opacity(
        opacity: alpha,
        child: Container(
          height: 40,
          decoration: BoxDecoration(
            color: col.withValues(alpha: first ? .6 : .2),
            borderRadius: BorderRadius.circular(6),
            border: late || early
                ? Border.all(color: late ? Colors.red : Colors.green, width: 2)
                : null,
          ),
          child: Stack(
            children: [
              Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      n(e.unit),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      e.id.startsWith('x')
                          ? (shown?.queuedNote ?? '')
                          : '${e.av.ceil()}',
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              if (late || early)
                Positioned(
                  top: 0,
                  right: 1,
                  child: Icon(
                    late ? SFIcons.chevronRight2 : SFIcons.chevronLeft2,
                    size: 12,
                    color: late ? Colors.red : Colors.green,
                  ),
                ),
            ],
          ),
        ),
      );
    }

    final timer = Container(
      height: 40,
      decoration: ShapeDecoration(
        shape: SquircleBorder(
          radius: 6,
          side: BorderSide(color: p.accent, width: 2),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(SFIcons.timer, size: 11),
          Text(
            '$cycles+${left - cycles * 100}',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
    final kids = <Widget>[
      for (final e in visible.take(cut))
        Expanded(child: chip(e, e.id == next.first.id)),
      if (timed) Expanded(child: timer),
      for (final e in visible.skip(cut))
        Expanded(
          child: chip(e, e.id == next.first.id, alpha: cycles == 0 ? .4 : 1),
        ),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          for (final (i, k) in kids.indexed) ...[
            if (i > 0) const SizedBox(width: 2),
            k,
          ],
        ],
      ),
    );
  }

  static const _dx = [-22.0, 18.0, -4.0, 30.0, -30.0, 6.0, 22.0, -14.0];
  static const _dy = [-6.0, 8.0, 18.0, -16.0, 12.0, -24.0, 26.0, 0.0];

  Widget _battle(Palette p) {
    final res = widget.result;
    final hp = _hpAt(step);
    final cur = current;
    final shields = step > 0 ? hits[step - 1].shields : res.shields;
    final en = step > 0 ? hits[step - 1].energy : const <int, double>{};
    final prog = _progressAt(hp);
    final lastW = _lastWave();
    final wave = _waveAt(hp);
    final dealt = _dealt;
    // 四個剛好占滿寬度（照 iOS：左右各 12 的內距）
    final cell = ((MediaQuery.of(context).size.width - 24 - 18) / 4)
        .floorToDouble()
        .clamp(40.0, 92.0)
        .toDouble();

    bool acting(int i) => cur.isNotEmpty && cur.first.src == i;

    String? noteOf(int i) {
      final own =
          cur.isNotEmpty &&
              cur.first.src == i &&
              (cur.first.note == '大招' || cur.first.note == '連擊')
          ? cur.first.note
          : null;
      if (own != null) return own;
      final hs = cur.where((h) => h.dst == i);
      bool skip(String x) =>
          x == '大招' || x == '連擊' || x == '立刻行動' || x.startsWith('拉條');
      for (final h in hs) {
        if (h.note != null && !skip(h.note!)) return h.note;
      }
      for (final h in hs) {
        if (h.shift != null &&
            !skip(h.shift!) &&
            h.shift != '延後' &&
            h.shift != '提前') {
          return h.shift;
        }
      }
      return null;
    }

    Widget tok(int i, bool foe) {
      final x = u[i];
      // 後台：暗一點、不畫護盾和充能（照 iOS）
      if (i >= team.length + foes.length) {
        return Opacity(
          opacity: acting(i) ? 1 : .55,
          child: SizedBox(
            width: cell,
            height: 82,
            child: AnimatedScale(
              scale: acting(i) ? 1.12 : 1,
              duration: const Duration(milliseconds: 150),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: wwToken(p, x, 52),
              ),
            ),
          ),
        );
      }
      final h = hp[i] ?? x.hp;
      final w = foe ? wwFoeToken(p, x, hp: h, h: 62) : wwToken(p, x, 70, hp: h);
      return SizedBox(
        width: cell,
        height: 82,
        child: AnimatedScale(
          scale: acting(i) ? 1.12 : 1,
          duration: const Duration(milliseconds: 150),
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: wwShield(p, shields[i] ?? 0, w),
              ),
              // 我方前排一律有充能條，沒有充能就是空條（照 iOS）
              if (!foe && i < team.length)
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 10,
                  child: ClipPath(
                    clipper: ShapeBorderClipper(
                      shape: SquircleBorder(radius: 2),
                    ),
                    child: LinearProgressIndicator(
                      value: (en[i] ?? 0).clamp(0.0, 1.0),
                      minHeight: 3,
                      color: (en[i] ?? 0) >= 1 ? Colors.orange : p.hsnuSky,
                      backgroundColor: p.fill,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    // 數字與備註放在最上層，和磚同一個版面，才不會被隔壁的磚蓋住
    Widget over(int i, bool foe) {
      final hs = cur.where((h) => h.dst == i).toList();
      final parts = foe
          ? [
              for (final h in hs)
                if (h.amount > 0)
                  (h.amount, _dmgColor(p, h.src), h.crit, h.lucky),
            ]
          : (hs.isEmpty || hs.fold(0, (a, h) => a + h.amount) == 0
                ? <(int, Color, bool, bool)>[]
                : [
                    (
                      hs.fold(0, (a, h) => a + h.amount),
                      Colors.red,
                      false,
                      false,
                    ),
                  ]);
      final note = noteOf(i);
      final last = parts.isEmpty ? 0.0 : (parts.length - 1) * .09;
      return SizedBox(
        width: cell,
        height: 82,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            for (final (k, e) in parts.indexed)
              Transform.translate(
                offset: parts.length == 1
                    ? Offset.zero
                    : Offset(_dx[k % 8], _dy[k % 8] - 4),
                child: WWDamageNumber(
                  key: ValueKey('$step-$i-$k'),
                  damage: e.$1,
                  color: e.$2,
                  crit: e.$3,
                  lucky: e.$4,
                  delay: k * .09,
                  lastDelay: last,
                ),
              ),
            if (note != null)
              Positioned(
                top: -10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: inkDecoration(p, fill: p.accent, radius: 12),
                  child: Text(
                    note,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: p.onAccent,
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    Widget grid(
      List<int> l,
      bool foe,
      Widget Function(int, bool) f, {
      double gap = 6,
      double run = 6,
    }) => Wrap(
      alignment: WrapAlignment.center,
      spacing: gap,
      runSpacing: run,
      children: [for (final i in l) f(i, foe)],
    );
    // 排版照 iOS：目前這一波的敵人、開戰字樣（48 高）、我方、後台
    Widget board(Widget Function(int, bool) f, {bool numbers = false}) =>
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            grid(
              [
                for (final i in foes)
                  if (u[i].wave == wave) i,
              ],
              true,
              f,
              gap: 4,
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 48,
              child: numbers || step != 0
                  ? null
                  : Center(
                      child: Text(
                        '開戰',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: p.ink,
                        ),
                      ),
                    ),
            ),
            const SizedBox(height: 12),
            grid(team, false, f, run: 10),
            if (back.isNotEmpty) ...[
              const SizedBox(height: 12),
              grid(back, false, f, gap: 4),
            ],
          ],
        );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: Column(
            children: [
              Row(
                children: [
                  Text(
                    prog.label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: p.ink,
                    ),
                  ),
                  const Spacer(),
                  if (lastW > 0)
                    Text(
                      '第 ${wave + 1}／${lastW + 1} 波',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: p.ink,
                      ),
                    ),
                  if (lastW > 0) const SizedBox(width: 8),
                  Text(
                    '本次傷害 $dealt',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: p.accent,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              ClipPath(
                clipper: ShapeBorderClipper(shape: SquircleBorder(radius: 3)),
                child: LinearProgressIndicator(
                  value: prog.value,
                  minHeight: 5,
                  color: p.accent,
                  backgroundColor: p.fill,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _timeline(p),
        const Spacer(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              board(tok),
              Positioned.fill(
                child: IgnorePointer(child: board(over, numbers: true)),
              ),
            ],
          ),
        ),
        const Spacer(),
        // 人多時排行用捲的，不把上面擠出畫面（照 iOS：最高 150）
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 150),
            child: SingleChildScrollView(child: _rankBody(p, step)),
          ),
        ),
        const SizedBox(height: 12),
        if (step < hits.length)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _pill(p, fast == 2 ? '2×' : '1×', _toggleFast),
              const SizedBox(width: 8),
              _pill(p, '跳過', _skip),
              const SizedBox(width: 8),
              _pill(p, '詳情', () => _detail(p)),
            ],
          ),
        const SizedBox(height: 22),
      ],
    );
  }

  // ───── 結算 ─────
  Widget _settle(Palette p) {
    final r = widget.result;
    final col = r.win ? p.accent : Colors.red;
    final sum = r.income.fold(0, (a, b) => a + b.$2);
    Widget card(List<Widget> kids) => Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: inkDecoration(p, fill: p.card, radius: Radii.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: kids,
      ),
    );
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 20, 12, 0),
            children: [
              Center(
                child: Text(
                  r.win ? '挑戰成功' : '挑戰失敗',
                  style: TextStyle(
                    fontSize: 40,
                    fontWeight: FontWeight.bold,
                    color: col,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    children: [
                      Row(
                        children: [
                          const Icon(
                            SFIcons.heartFill,
                            color: _heart,
                            size: 28,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${r.health}',
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                              color: _heart,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        r.healthChange == 0
                            ? '生命不變'
                            : '${r.healthChange > 0 ? '+' : ''}${r.healthChange}',
                        style: TextStyle(fontSize: 12, color: p.sec),
                      ),
                    ],
                  ),
                  const SizedBox(width: 32),
                  Column(
                    children: [
                      Text(
                        'Lv.${r.level}',
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: _lv,
                        ),
                      ),
                      Text(
                        '商店等級',
                        style: TextStyle(fontSize: 12, color: p.sec),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 22),
              if (r.income.isNotEmpty)
                card([
                  Row(
                    children: [
                      const Text(
                        '金幣收入總覽',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      const Icon(
                        SFIcons.moneyDollarCircleFill,
                        size: 22,
                        color: Color(0xFFE0A100),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '$sum',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  for (final i in r.income) ...[
                    Divider(height: 20, color: p.separator),
                    Row(
                      children: [
                        Text(i.$1, style: const TextStyle(fontSize: 17)),
                        const Spacer(),
                        const Icon(
                          SFIcons.moneyDollarCircleFill,
                          size: 20,
                          color: Color(0xFFE0A100),
                        ),
                        const SizedBox(width: 6),
                        Text('${i.$2}', style: const TextStyle(fontSize: 17)),
                      ],
                    ),
                  ],
                ]),
              card([_rankBody(p, r.hits.length)]),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 22),
          child: PrimaryButton(
            label: '繼續挑戰',
            height: 50,
            width: double.infinity,
            onTap: () => Navigator.pop(context),
          ),
        ),
      ],
    );
  }

  // ───── 戰鬥暫停（詳情）─────
  void _detail(Palette p) {
    setState(() => paused = true);
    presentSheet<void>(context, (c) => _detailSheet(c, p)).whenComplete(() {
      if (mounted) setState(() => paused = false);
    });
  }

  Widget _rowBox(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: child,
  );

  Widget _infoRow(Palette p, String label, String value) => _rowBox(
    Row(
      children: [
        Text(label, style: const TextStyle(fontSize: 17)),
        const Spacer(),
        Text(value, style: TextStyle(fontSize: 17, color: p.sec)),
      ],
    ),
  );

  String _posLine(WWUnit x) =>
      '${wwPosName[x.pos] ?? '他'}詞${(x.extra ?? []).map((e) => '＋${wwPosName[e] ?? ''}').join()}${x.puller == true ? '・拉條手' : ''}';

  Widget _unitRow(Palette p, int i) {
    final x = u[i];
    final gear = widget.info.gear[x.name] ?? const <String>[];
    return _rowBox(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                x.name,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '★' * x.star,
                style: const TextStyle(fontSize: 12, color: Colors.orange),
              ),
              const Spacer(),
              Text(
                _posLine(x),
                style: TextStyle(fontSize: 15, color: wwPosColor(p, x.pos)),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '攻 ${x.atk.toInt()}　血 ${x.hp.toInt()}　速 ${x.spd.toInt()}',
            style: TextStyle(fontSize: 12, color: p.sec),
          ),
          if (gear.isNotEmpty)
            Text('裝備：${gear.join('、')}', style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }

  Widget _traitRow(Palette p, (String, String) t) {
    final cnt = [...team, ...back].where((i) => u[i].counts(t.$2)).length;
    final fx = wwEffects(t.$2);
    return _rowBox(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${t.$1} $cnt',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: wwPosColor(p, t.$2),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            fx[((cnt ~/ 2).clamp(1, 3)) - 1],
            style: TextStyle(fontSize: 12, color: p.sec),
          ),
        ],
      ),
    );
  }

  Widget _enemyRow(Palette p, int i, Map<int, double> hp) {
    final f = u[i];
    final now = (hp[i] ?? 0).clamp(0, 1e12).toInt();
    final weak = f.weak;
    return _rowBox(
      Row(
        children: [
          Text(
            '${f.name}　$now／${f.hp.toInt()}',
            style: const TextStyle(fontSize: 17),
          ),
          const Spacer(),
          if (weak != null)
            Text(
              '怕${wwPosName[weak] ?? ''}詞・${wwPosName[f.eager ?? ''] ?? ''}詞提前',
              style: TextStyle(fontSize: 12, color: p.sec),
            ),
        ],
      ),
    );
  }

  Widget _detailSheet(BuildContext c, Palette p) {
    final hp = _hpAt(step);
    final inf = widget.info;
    final wave = _waveAt(hp);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
          child: Row(
            children: [
              const SizedBox(width: 48),
              const Expanded(
                child: Center(
                  child: Text(
                    '戰鬥暫停',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              TextBtn(label: '繼續', onTap: () => Navigator.pop(c)),
            ],
          ),
        ),
        Expanded(
          child: CustomScrollView(
            slivers: [
              Sec(
                header: widget.title,
                children: [
                  _infoRow(p, '生命', '${inf.health}'),
                  _infoRow(p, '金幣', '${inf.gold}'),
                  _infoRow(p, '商店等級', 'Lv.${inf.level}'),
                  for (final a in inf.affixes)
                    _rowBox(
                      Text(
                        a,
                        style: const TextStyle(
                          fontSize: 17,
                          color: Colors.orange,
                        ),
                      ),
                    ),
                ],
              ),
              Sec(
                header: '場上',
                children: [for (final i in team) _unitRow(p, i)],
              ),
              if (back.isNotEmpty)
                Sec(
                  header: '後台',
                  children: [for (final i in back) _unitRow(p, i)],
                ),
              if (traits.isNotEmpty)
                Sec(
                  header: '羈絆',
                  children: [for (final t in traits) _traitRow(p, t)],
                ),
              Sec(header: '傷害分布', children: [_rowBox(_rankBody(p, step))]),
              Sec(
                header: '敵人',
                children: [
                  for (final i in foes.where((i) => u[i].wave == wave))
                    _enemyRow(p, i, hp),
                ],
              ),
              if (inf.strategies.isNotEmpty)
                Sec(
                  header: '投資策略',
                  children: [
                    for (final s in inf.strategies)
                      _rowBox(Text(s, style: const TextStyle(fontSize: 17))),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}
