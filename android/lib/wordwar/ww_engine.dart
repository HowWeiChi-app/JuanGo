// 字庫戰爭引擎：純邏輯，不碰 UI（對應 iOS WordWarEngine.swift）
import 'ww_data.dart';
import 'ww_run.dart' show WordWarRun;

class WWUnit {
  String name, pos;
  int star;
  double atk, spd, hp;
  int? level;
  int wave = 0;
  double crit = 0, combo = 0, shield = 0;
  String? weak, eager;
  bool? puller;
  double stackAtk = 0, stackHit = 0;
  List<String>? extra;
  WWUnit({this.name = '', this.pos = '', this.star = 1, required this.atk, required this.spd, required this.hp});

  bool counts(String p) => pos == p || (extra?.contains(p) ?? false);
  static double cost(int level) => WWBalance.list('costPower')[level.clamp(1, 6) - 1];

  factory WWUnit.word(WWWord w, int star) {
    final n = w.term.runes.length, g = w.level;
    final vowels = w.term.toLowerCase().split('').where((c) => 'aeiou'.contains(c)).length;
    final main = w.pos.split('/').first;
    final u = WWUnit(
      name: w.term,
      pos: const {'v.': 'v', 'n.': 'n', 'adj.': 'a', 'adv.': 'd'}[main] ?? '',
      star: star,
      atk: (80 + g * 15 + n * 4) * cost(g) * WWBalance.list('starAtk')[star - 1] * WWBattle.scale * WWBattle.power,
      spd: (145 - n * 4 + vowels * 3).clamp(80, 1000).toDouble() * WWBalance.list('starSpd')[star - 1],
      hp: (400 + g * 60 + n * 10) * cost(g) * WWBalance.list('starHp')[star - 1] * WWBattle.scale,
    );
    u.level = g.clamp(1, 6);
    return u;
  }

  Map<String, dynamic> toJson() => {
        'name': name, 'pos': pos, 'star': star, 'atk': atk, 'spd': spd, 'hp': hp,
      };
}

class WWHit {
  int src, dst, amount;
  double srcHP, dstHP;
  int turn = 0;
  double clock = 0, limit = 0;
  Map<int, double> av = {}, shields = {}, energy = {};
  String? note;
  int reflected = 0;
  int? queued;
  String? queuedNote, shift;
  bool crit = false, lucky = false;
  WWHit(this.src, this.dst, this.amount, this.srcHP, this.dstHP);
}

class WWResult {
  double? progress;
  bool win;
  int survivors, actions;
  List<WWHit> hits;
  Map<int, double> start, speed, shields;
  double limit;
  List<(String, String)> traits;
  List<(String, int)> income = [];
  int health = 0, healthChange = 0, level = 1;
  WWResult(this.win, this.survivors, this.actions, this.hits, this.start, this.limit, this.speed, this.shields, this.traits);
}

class _F {
  WWUnit u;
  int side, i;
  bool back, ready = false;
  int own = 0, trait = 0;
  double buff = 0, energy = 0, dealt = 0, charge = 0;
  int acted = 0, struck = 0;
  double hp, max, shield, spd, bonus, av;
  _F(this.u, this.side, this.i, {this.back = false, required this.hp, required this.max, required this.shield, required this.spd, required this.bonus, this.av = 0});
}

class WWBattle {
  static double get scale => WWBalance.v('scale');
  static double get power => WWBalance.current.power;
  static const rewardNodes = {0, 3, 7, 11};
  static int get rewardGold => WWBalance.current.rewardGold;
  static Map<int, double> get shields => {for (final e in WWBalance.current.shields.entries) int.parse(e.key): e.value};
  static Map<int, int> get damage => {for (final e in WWBalance.current.damage.entries) int.parse(e.key): e.value};
  static double get enemyGrowth => WWBalance.current.enemyGrowth ?? 0.1;
  static double get allyGrowth => WWBalance.current.allyGrowth ?? 0.04;
  static double multiplier(int d) => (1 + enemyGrowth * (d - 1)) / (1 + enemyGrowth * 4);
  static double plane(int node) => (WWBalance.current.planes ?? [1, 1.05, 1.1])[node < 5 ? 0 : node < 9 ? 1 : 2];
  static double atkMultiplier(int d) => WWBalance.v('enemyAtk') * multiplier(d);
  static int source(int node) => WordWarRun.eventNodes.contains(node) && WWBalance.current.enemies['${node - 1}'] != null ? node - 1 : node;
  static const noLimit = 1000000.0;
  static double timeLimit(int node) => WWBalance.list('timeLimit')[node < 5 ? 0 : node < 9 ? 1 : 2];

  static List<WWUnit> foes(int node, double mult, {double? atk}) {
    final out = <WWUnit>[];
    final waves = WWBalance.current.enemies['${source(node)}'] ?? [];
    for (var k = 0; k < waves.length; k++) {
      for (final g in waves[k]) {
        for (var j = 0; j < g.n; j++) {
          final u = WWUnit(name: g.boss ? '頭目' : '小怪', atk: g.atk * (atk ?? mult) * scale, spd: 100, hp: g.hp * (rewardNodes.contains(source(node)) ? 1 : mult));
          u.wave = k;
          out.add(u);
        }
      }
    }
    return out;
  }

  static WWResult fight(List<WWUnit> team, List<WWUnit> foes, WWRandom rng,
      {double foeShield = 0, List<WWUnit> support = const [], double limit = 150, String? resist, bool gale = false, bool foeCrit = false, bool pick = true}) {
    int tier(String p) => ((team + support).where((u) => u.counts(p)).length ~/ 2).clamp(0, 3);
    final v = tier('v'), n = tier('n'), a = tier('a'), d = tier('d');
    final atkB = WWBalance.list('bondAtk')[v], combo = WWBalance.list('bondCombo')[v];
    final shieldV = WWBalance.list('bondShield')[n] * scale;
    final dr = WWBalance.list('bondDr')[n], reflect = WWBalance.list('bondReflect')[n];
    final crit = WWBalance.list('bondCrit')[a], critDmg = WWBalance.v('critBase') + WWBalance.list('bondCritDmg')[a];
    final spdB = WWBalance.list('bondSpd')[d], pull = WWBalance.list('bondPull')[d];
    final auras = team.where((u) => u.star == 4 && u.pos.isNotEmpty).map((u) => u.pos).toSet();
    final all = <_F>[
      for (var i = 0; i < team.length; i++)
        _F(team[i], 0, i, hp: team[i].hp, max: team[i].hp, shield: shieldV + team[i].shield, spd: team[i].spd * (1 + spdB), bonus: atkB + (auras.contains(team[i].pos) ? WWBalance.v('auraBonus') : 0)),
      for (var i = 0; i < foes.length; i++)
        _F(foes[i], 1, i, hp: foes[i].hp, max: foes[i].hp, shield: foes[i].wave == 0 ? foeShield : 0, spd: foes[i].spd, bonus: 0),
      for (var i = 0; i < support.length; i++)
        _F(support[i], 0, team.length + i, back: true, hp: support[i].hp, max: support[i].hp, shield: 0, spd: support[i].spd * (1 + spdB), bonus: atkB),
    ];
    final traits = <(String, String)>[];
    for (final t in [('v', v, '動詞羈絆'), ('n', n, '名詞羈絆'), ('a', a, '形容羈絆'), ('d', d, '副詞羈絆')]) {
      final pos = t.$1, level = t.$2, name = t.$3;
      if (level <= 0) continue;
      final members = (team + support).where((u) => u.counts(pos)).toList();
      final p = members.fold(0.0, (s, u) => s + u.atk) / (members.isEmpty ? 1 : members.length);
      final f = _F(WWUnit(name: name, atk: p, spd: WWBalance.v('traitSpd'), hp: 1), 0, team.length + foes.length + support.length + traits.length,
          back: true, hp: 1, max: 1, shield: 0, spd: WWBalance.v('traitSpd'), bonus: 0);
      f.ready = true;
      f.trait = level;
      all.add(f);
      traits.add((name, pos));
    }
    for (final f in all) {
      f.av = 10000 / f.spd * (gale && f.side == 1 ? 1 - WWBalance.v('gale') : 1);
    }
    var clock = 0.0, nextRound = 100.0, acts = 0, ours = 0;
    final hits = <WWHit>[];
    bool chance(double p) => p > 0 && rng.nextDouble() < p;
    var wave = 0;
    List<int> alive(int side) => [for (var k = 0; k < all.length; k++) if (all[k].side == side && all[k].hp > 0 && !all[k].back && (side == 0 || all[k].u.wave == wave)) k];
    final waves = foes.isEmpty ? 0 : foes.map((e) => e.wave).reduce((a, b) => a > b ? a : b);
    bool bossDown() => all.any((f) => f.side == 1 && f.u.name == '頭目' && f.hp <= 0);
    bool present(int k) => all[k].hp > 0 && (!all[k].back || all[k].ready) && (all[k].side == 0 || all[k].u.wave == wave);
    Map<int, double> gauge() => {for (var k = 0; k < all.length; k++) if (present(k)) k: all[k].av};
    Map<int, double> charges() => {for (var k = 0; k < all.length; k++) if (all[k].side == 0 && !all[k].back) k: all[k].energy / 100};
    Map<int, double> walls() => {for (var k = 0; k < all.length; k++) k: all[k].shield};
    final start = gauge();
    final startShields = walls();
    final speed = {for (var k = 0; k < all.length; k++) k: all[k].spd};
    var end = limit, fallen = 0;
    void checkDeaths() {
      final c = all.where((f) => f.side == 0 && !f.back && f.hp <= 0).length;
      for (var x = fallen; x < (c > fallen ? c : fallen); x++) {
        final left = end - clock;
        if (left > 0) end -= [20.0, left - ((left / 100).ceil() - 1) * 100].reduce((a, b) => a < b ? a : b);
      }
      fallen = c;
    }

    WWResult done(bool win, int sv) => WWResult(win, sv, acts, hits, start, limit, speed, startShields, traits);
    int? again;
    while (acts < 200) {
      final a0 = alive(0), a1 = alive(1);
      if (bossDown()) break;
      if (a0.isNotEmpty && a1.isEmpty && wave < waves) {
        wave += 1;
        for (final k in alive(1)) {
          all[k].av = 10000 / all[k].spd;
          all[k].shield = foeShield;
        }
        if (hits.isNotEmpty) {
          hits.last.av = gauge();
          hits.last.shields = walls();
        }
        continue;
      }
      if (a0.isEmpty || a1.isEmpty) return done(a0.isNotEmpty, a1.length);
      final live = [for (var k = 0; k < all.length; k++) if (present(k)) k];
      int? burst;
      for (final k in live) {
        if (all[k].side == 0 && !all[k].back && all[k].energy >= 100) {
          burst = k;
          break;
        }
      }
      if (again != null && all[again].hp <= 0) again = null;
      final comboTurn = burst == null ? again : null;
      if (comboTurn != null) again = null;
      int s;
      if (burst != null) {
        s = burst;
      } else if (comboTurn != null) {
        s = comboTurn;
      } else {
        s = live.first;
        for (final k in live.skip(1)) {
          final x = all[k], y = all[s];
          final c = x.av != y.av ? x.av.compareTo(y.av) : x.spd != y.spd ? (-x.spd).compareTo(-y.spd) : x.side != y.side ? x.side.compareTo(y.side) : x.i.compareTo(y.i);
          if (c < 0) s = k;
        }
      }
      final step = burst == null && comboTurn == null ? all[s].av : 0.0;
      if (step.ceil() > (end - clock).ceil()) break;
      for (final k in live) {
        all[k].av -= step;
      }
      clock += step;
      while (clock >= nextRound) {
        nextRound += 100;
        for (final k in a0) {
          all[k].shield = all[k].shield > shieldV + all[k].u.shield ? all[k].shield : shieldV + all[k].u.shield;
        }
      }
      final mine = all[s].side == 0;
      if (all[s].trait > 0) {
        final level = all[s].trait, kind = traits[all[s].i - (team.length + foes.length + support.length)].$2;
        var top = alive(0).first;
        for (final k in alive(0).skip(1)) {
          final x = all[k], y = all[top];
          final c = x.dealt != y.dealt ? x.dealt.compareTo(y.dealt) : x.u.atk != y.u.atk ? x.u.atk.compareTo(y.u.atk) : (-k).compareTo(-top);
          if (c > 0) top = k;
        }
        final first = hits.length;
        void record(int t, int amount, String? note) {
          final h = WWHit(s, t, amount, all[s].hp, all[t].hp < 0 ? 0 : all[t].hp)..turn = acts..clock = clock..limit = end..note = note;
          hits.add(h);
        }
        if (pick && kind != 'v') {
          final base = all[s].u.atk * WWBalance.v('traitDamage') * level;
          void strike(int t, double damage, String label, {bool crit = false}) {
            final blocked = all[t].shield < damage ? all[t].shield : damage;
            all[t].shield -= blocked;
            all[t].hp -= damage - blocked;
            all[s].dealt += damage;
            hits.add(WWHit(s, t, damage.toInt(), all[s].hp, all[t].hp < 0 ? 0 : all[t].hp)..turn = acts..clock = clock..limit = end..shift = label..crit = crit);
          }
          if (kind == 'n') {
            final l = alive(1);
            if (l.isNotEmpty) {
              var t = l.first;
              for (final k in l.skip(1)) {
                if (all[t].shield < all[k].shield) t = k;
              }
              all[t].shield = 0;
              strike(t, base, '破盾');
            }
          } else if (kind == 'a') {
            final l = alive(1);
            if (l.isNotEmpty) {
              var t = l.first;
              for (final k in l.skip(1)) {
                if (all[t].hp < all[k].hp) t = k;
              }
              strike(t, base * WWBalance.v('strikeA'), '重擊', crit: true);
            }
          } else {
            for (var x = 0; x < 3; x++) {
              final l = alive(1);
              if (l.isNotEmpty) strike(rng.pick(l), base * WWBalance.v('strikeD'), '追擊');
            }
          }
        }
        switch (kind) {
          case 'v':
            for (final t in alive(1)) {
              var amount = all[s].u.atk * WWBalance.v('traitDamage') * level;
              final total = amount;
              final blocked = all[t].shield < amount ? all[t].shield : amount;
              all[t].shield -= blocked;
              amount -= blocked;
              all[t].hp -= amount;
              all[s].dealt += total;
              record(t, total.toInt(), null);
            }
          case 'n':
            final x = WWBalance.list('traitBuff')[level - 1];
            all[top].buff = x;
            record(top, 0, '攻擊 +${(x * 100).round()}%');
          case 'a':
            final x = WWBalance.list('traitHaste')[level - 1];
            final nw = all[top].u.spd * (1 + spdB) * (1 + x);
            all[top].av *= all[top].spd / nw;
            all[top].spd = nw;
            record(top, 0, '速度 +${(x * 100).round()}%');
          default:
            if (level >= 3) {
              for (final t in alive(0)) {
                all[t].av = 0;
                record(t, 0, '立刻行動');
              }
            } else {
              final x = WWBalance.list('traitPull')[level - 1];
              all[top].av *= 1 - x;
              record(top, 0, '拉條 ${(x * 100).round()}%');
            }
        }
        acts += 1;
        all[s].av = 10000 / all[s].spd;
        final g = gauge(), w = walls(), e = charges();
        for (var k = first; k < hits.length; k++) {
          hits[k].av = g;
          hits[k].shields = w;
          hits[k].energy = e;
        }
        continue;
      }
      final ult = burst != null;
      if (ult) all[s].energy = 0;
      final extra = comboTurn != null;
      if (!mine) all[s].own += 1;
      final aoe = mine ? all[s].u.pos == 'a' : all[s].u.name == '頭目' && all[s].own % WWBalance.i('bossAoeEvery') == 0;
      final first = hits.length;
      final shifted = <int>{};
      try {
        final targets = alive(1 - all[s].side);
        if (!(targets.isEmpty || all[s].hp <= 0 || bossDown())) {
          final parts = (mine && pick ? WWBalance.posParts[all[s].u.pos] : null) ??
              (all[s].u.pos == 'v' ? WWBalance.list('verbParts') : all[s].u.name == '頭目' ? WWBalance.list('bossParts') : [1.0]);
          int? boss;
          if (mine) {
            for (final k in targets) {
              if (all[k].u.name == '頭目') {
                boss = k;
                break;
              }
            }
          }
          final order = aoe ? targets : <int>[boss ?? (pick ? rng.pick(targets) : targets[0])];
          for (final t in order) {
            final swing = aoe && pick ? 1 + WWBalance.v('aoeSpread') * rng.range(-1, 1) : 1.0;
            for (final part in parts) {
              if (!((pick || all[t].hp > 0) && all[s].hp > 0)) continue;
              final fs = all[s];
              var amount = fs.u.atk *
                  (1 + fs.bonus + fs.buff + fs.u.stackAtk * (fs.acted < 8 ? fs.acted : 8) + fs.u.stackHit * (fs.struck < 10 ? fs.struck : 10)) *
                  (ult ? WWBalance.v('ultPower') : 1) *
                  (aoe ? 0.5 : 1) *
                  swing *
                  part *
                  (mine && fs.u.pos == resist ? 1 - WWBalance.v('picky') : 1);
              var critical = false, lucky = false;
              if (mine && pick) {
                amount *= 1 + WWBalance.damageSpread * rng.range(-1, 1);
                if (chance(WWBalance.luckyChance)) {
                  lucky = true;
                  amount *= WWBalance.luckyPower;
                }
              }
              // 敵人的傷害一樣在範圍內抽；有「致命突襲」詞條時敵人也可能暴擊
              if (!mine && pick) {
                amount *= 1 + WWBalance.damageSpread * rng.range(-1, 1);
                if (foeCrit && chance(WWBalance.v('foeCrit'))) {
                  critical = true;
                  amount *= WWBalance.v('foeCritPower');
                }
              }
              if (mine && chance(crit + fs.u.crit + (pick ? WWBalance.baseCrit : 0))) {
                critical = true;
                amount *= critDmg > WWBalance.v('critBase') ? critDmg : WWBalance.v('critBase');
                if (a >= 3) {
                  int? low;
                  for (final k in a0) {
                    if (low == null || all[k].hp / all[k].max < all[low].hp / all[low].max) low = k;
                  }
                  if (low != null && all[low].hp > 0) all[low].hp = [all[low].max, all[low].hp + WWBalance.v('aHeal') * scale].reduce((x, y) => x < y ? x : y);
                }
              }
              final minions = mine && pick && all[t].u.name == '頭目' ? alive(1).where((k) => k != t).toList() : <int>[];
              final shared = minions.isEmpty ? 0.0 : amount * WWBalance.bossShare;
              amount -= shared;
              for (final m in minions) {
                final each = shared / minions.length;
                all[m].hp -= each;
                fs.dealt += each;
                hits.add(WWHit(s, m, each.toInt(), fs.hp < 0 ? 0 : fs.hp, all[m].hp < 0 ? 0 : all[m].hp)..turn = acts..clock = clock..limit = end);
              }
              var blocked = 0.0;
              if (all[t].shield > 0) {
                if (all[t].side == 0) amount *= 1 - dr;
                final brk = mine && v >= 3 ? WWBalance.v('shieldBreak') : 1.0;
                blocked = all[t].shield < amount * brk ? all[t].shield : amount * brk;
                all[t].shield -= blocked;
                amount -= blocked / brk;
              }
              all[t].hp -= (blocked > 0 ? 0 : 1) > amount ? (blocked > 0 ? 0 : 1) : amount;
              all[t].struck += 1;
              fs.dealt += amount + blocked;
              if (all[t].side == 0) all[t].energy = [100.0, all[t].energy + WWBalance.v('ultHit')].reduce((x, y) => x < y ? x : y);
              final back = reflect > 0 && all[t].side == 0 ? (amount + blocked) * reflect : 0.0;
              fs.hp -= back;
              hits.add(WWHit(s, t, (amount + blocked).toInt(), fs.hp < 0 ? 0 : fs.hp, all[t].hp < 0 ? 0 : all[t].hp)
                ..turn = acts
                ..clock = clock
                ..limit = end
                ..reflected = back.toInt()
                ..crit = critical
                ..lucky = lucky);
              final pos = fs.u.pos;
              if (mine && all[t].hp > 0 && pos.isNotEmpty && (pos == all[t].u.weak || pos == all[t].u.eager) && shifted.add(t)) {
                final late = pos == all[t].u.weak;
                final st = 10000 / all[t].spd * WWBalance.shiftEnemy;
                all[t].av = [0.0, all[t].av + (late ? st : -st)].reduce((x, y) => x > y ? x : y);
                hits.last.shift = late ? '延後' : '提前';
              }
            }
          }
        }
        if (mine && !ult && !extra && !all[s].back && all[s].u.puller == true && all[s].hp > 0) {
          int? ally;
          for (final k in alive(0)) {
            if (k == s) continue;
            if (ally == null || all[k].u.atk > all[ally].u.atk || (all[k].u.atk == all[ally].u.atk && -k > -ally)) ally = k;
          }
          if (ally != null) {
            final x = WWBalance.pullAlly[all[s].u.star - 1];
            all[ally].av *= 1 - x;
            hits.add(WWHit(s, ally, 0, all[s].hp, all[ally].hp)..turn = acts..clock = clock..limit = end..shift = '拉條 ${(x * 100).round()}%');
          }
        }
        all[s].acted += 1;
        checkDeaths();
        if (mine && !ult && all[s].hp > 0 && chance(extra ? WWBalance.list('comboAgain')[all[s].u.star - 1] : combo + all[s].u.combo)) again = s;
        if (mine && !all[s].back && !ult) all[s].energy = [100.0, all[s].energy + WWBalance.v('ultGain')].reduce((x, y) => x < y ? x : y);
        if (first < hits.length && (ult || extra)) hits[first].note = ult ? '大招' : '連擊';
        for (var k = first; k < hits.length; k++) {
          hits[k].limit = end;
        }
        acts += 1;
        if (ult) continue;
        if (!extra) all[s].av = 10000 / all[s].spd;
        if (all[s].back) {
          all[s].ready = false;
          all[s].charge = 0;
          continue;
        }
        if (mine) {
          for (final f in all) {
            if (f.back && !f.ready && all[s].u.counts(f.u.pos) && f.u.pos.isNotEmpty) {
              f.charge += 1 / support.length;
              if (f.charge > 0.999) {
                f.ready = true;
                f.av = 10000 / f.spd;
              }
            }
          }
        }
        if (mine && !extra) {
          final cut = pull + (all[s].u.star == 4 ? WWBalance.v('auraPull') : 0);
          final cap = WWBalance.v('pullCap');
          all[s].av *= 1 - (cut < cap ? cut : cap);
          ours += 1;
          if (d >= 3 && ours % WWBalance.i('dEvery') == 0) {
            for (final k in alive(1)) {
              all[k].av += 10000 / all[k].spd * WWBalance.v('dDelay');
            }
          }
        }
      } finally {
        final g = gauge(), w = walls(), e = charges();
        int? full;
        for (var k = 0; k < all.length; k++) {
          if (present(k) && all[k].side == 0 && !all[k].back && all[k].energy >= 100) {
            full = k;
            break;
          }
        }
        final next = full ?? (again != null && all[again].hp > 0 ? again : null);
        for (var k = first; k < hits.length; k++) {
          hits[k].av = g;
          hits[k].shields = w;
          hits[k].energy = e;
          hits[k].queued = next;
          hits[k].queuedNote = next == null ? null : full != null ? '大招' : '連擊';
        }
      }
    }
    final down = bossDown();
    final left = down ? 0 : alive(1).length;
    return done((down || (left == 0 && wave == waves)) && alive(0).isNotEmpty, left);
  }
}
