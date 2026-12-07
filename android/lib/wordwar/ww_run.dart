// 一局字庫戰爭的狀態與流程（對應 iOS WordWarEngine 的 WordWarRun ＋ Items/Tactics/Stages 的 extension）
import 'ww_data.dart';
import 'ww_engine.dart';

class WWOffer {
  int id, difficulty, cost;
  String term;
  bool isNew;
  bool? sold;
  WWOffer(this.id, this.term, this.isNew, this.difficulty, this.cost, [this.sold]);
  WWOffer.fromJson(Map j) : this(j['id'], j['term'], j['isNew'], j['difficulty'], j['cost'] ?? 1, j['sold']);
  Map<String, dynamic> toJson() => {'id': id, 'term': term, 'isNew': isNew, 'difficulty': difficulty, 'cost': cost, if (sold != null) 'sold': sold};
}

class WWSupply {
  String term, item;
  bool owned;
  WWSupply(this.term, this.item, this.owned);
  WWSupply.fromJson(Map j) : this(j['term'], j['item'], j['owned']);
  Map<String, dynamic> toJson() => {'term': term, 'item': item, 'owned': owned};
}

class WWPlan {
  String tactic;
  int node;
  WWPlan(this.tactic, this.node);
  WWPlan.fromJson(Map j) : this(j['tactic'], j['node']);
  Map<String, dynamic> toJson() => {'tactic': tactic, 'node': node};
}

/// 投資策略（遭遇事件三選一）
class WWTactic {
  static const ids = 'cash rush crate heal gloves scope boots bossAtk rewardGold';
  static bool known(String id) => ids.split(' ').contains(id) || WWBalance.content.tactic(id) != null;
  static List<String> get allCases => [...ids.split(' '), ...WWBalance.content.tactics.map((e) => e.id)];
  static WWCTactic? custom(String id) => WWBalance.content.tactic(id);
  static String? grant(String id) {
    final g = const {'gloves': 'gloves', 'scope': 'scope', 'boots': 'boots'}[id] ?? custom(id)?.grant;
    return g != null && WWItem.known(g) ? g : null;
  }

  static int? target(String id, int node) {
    switch (id) {
      case 'gloves' || 'scope' || 'boots' || 'rewardGold': return node + 1;
      case 'bossAtk': return node + 2;
    }
    final c = custom(id);
    if (c == null) return null;
    return c.grant != null ? node + (c.grantAt ?? 1) : c.atk != null ? node + (c.atkAt ?? 2) : null;
  }

  static String text(String id, int node) {
    final tg = target(id, node);
    final t = tg == null ? '' : wwNodeLabel(tg);
    switch (id) {
      case 'cash': return '週轉金：立即 +${WWBalance.i('tacticCash')} 金幣';
      case 'rush': return '速成班：商店立即升 1 級';
      case 'crate': return '補給箱：立即獲得 1 件隨機裝備';
      case 'heal': return '療養：立即回復 ${(WWBalance.v('tacticHeal') * 100).toInt()}% 生命';
      case 'gloves': return '連擊訓練：到 $t 時獲得連擊手套';
      case 'scope': return '瞄準訓練：到 $t 時獲得準星';
      case 'boots': return '輕裝訓練：到 $t 時獲得疾風靴';
      case 'bossAtk': return '備戰頭目：$t 的頭目戰全隊攻擊 +${(WWBalance.v('tacticBoss') * 100).toInt()}%';
      case 'rewardGold': return '豐收：$t 獎勵關的金幣 ×2';
    }
    return custom(id)?.text.replaceAll('{at}', t) ?? '（需要更新才看得到）';
  }
}

/// 節點的位面編號：「2-3」＝位面二第 3 格
String wwNodeLabel(int node, {bool supply = false}) {
  final p = node < 5 ? 0 : node < 9 ? 1 : 2;
  final lower = const [0, 5, 9][p];
  final events = WordWarRun.eventNodes.where((e) => e >= lower && e <= node).length;
  return '${p + 1}-${node - lower + events + (supply ? 0 : 1)}';
}

class WordWarRun {
  static const eventNodes = {2, 6, 10};
  static const benchSlots = 8;
  String version = 'm4';
  WWRandom rng;
  int difficulty;
  List<WWWord> pool;
  Set<String> undrawn;
  Map<String, int> copies = {};
  List<String> recruited = [];
  Set<String> suspended = {}, lastShelf = {};
  List<WWOffer> shelf = [];
  bool locked = false;
  int node = 0, gold, health = 100, level = 1, sinceUpgrade = 0, streak = 0;
  bool? lastWin;
  int refreshes = 0;
  bool freeRefresh = false;
  int nextID = 0;
  bool? cleared;
  Map<String, int>? asked;
  int? stage;
  bool? lesson;
  bool? practice; // 離線模式開的局：只是練習，不記進度
  List<String>? affixes;
  String? resist;
  bool? insured;
  int? visited, xp;
  String? rerolled;
  List<String>? strategies;
  List<String>? items;
  Map<String, List<String>>? equipped;
  String? shopItem;
  List<String>? tacticOffer;
  List<int>? tacticDone;
  List<WWPlan>? plans;
  List<WWSupply>? supplyOffer;
  Map<String, List<int>>? askLog;
  int? lastType;
  List<String>? box;
  Map<String, int> spots = {};

  WordWarRun(WWRules r, this.difficulty, List<WWWord> words, int seed)
      : rng = WWRandom(seed),
        pool = [],
        undrawn = {},
        gold = r.startGold {
    final mixed = rng.shuffled(words);
    pool = [for (var k = 0; k < r.perLevel.length; k++) ...mixed.where((w) => w.level == k + 1).take(r.perLevel[k])];
    undrawn = pool.map((e) => e.term).toSet();
  }

  WWWord? word(String t) => pool.cast<WWWord?>().firstWhere((w) => w!.term == t, orElse: () => null);
  int zone(String t) => (spots[t] ?? 20) ~/ 10;
  int capacity(int z, WWRules r) => z == 0 ? r.population[level - 1] : z == 1 ? WWBalance.list('backSlots')[level - 1].toInt() : benchSlots;
  int count(int z) => recruited.where((e) => zone(e) == z).length;
  String? occupant(int z, int slot) => recruited.cast<String?>().firstWhere((e) => spots[e] == z * 10 + slot, orElse: () => null);
  int? freeSpot() {
    for (var i = 0; i < benchSlots; i++) {
      if (occupant(2, i) == null) return 20 + i;
    }
    return null;
  }

  bool hasRoom(WWRules r) => benchFree(r) > 0;
  int spares(String t, WWRules r) {
    final c = copies[t] ?? 0;
    final th = took('hell') ? WWBalance.list('hellStars').map((e) => e.toInt()).toList() : r.starCopies;
    final ok = th.where((x) => x <= c);
    return c - (ok.isEmpty ? c : ok.last);
  }

  int benchFree(WWRules r) => benchSlots - count(2) - recruited.fold(0, (a, t) => a + spares(t, r));
  bool needsRoom(WWOffer o, WWRules r) {
    final c = copies[o.term] ?? 0;
    return o.isNew || stars(c + r.copiesOf(o.cost), r) == stars(c, r);
  }

  WWUnit? unit(String t, WWRules r) {
    final w = word(t);
    if (w == null) return null;
    final u = WWUnit.word(w, stars(copies[t] ?? 0, r) < 1 ? 1 : stars(copies[t] ?? 0, r));
    final boost = (1 + WWBattle.allyGrowth * (difficulty - 1)) / (1 + WWBattle.allyGrowth * 4);
    u.atk *= boost;
    u.hp *= boost;
    if (stage != null) u.spd *= WWStage.at(stage!).allySpd;
    if (has('longWord') && t.runes.length >= WWBalance.i('longLetters')) u.spd *= 1 - WWBalance.v('longSlow');
    for (final i in gear(t)) {
      WWItem.apply(i, u);
    }
    u.puller = wwPuller(t) ? true : null;
    return u;
  }

  List<WWUnit> units(int z, WWRules r) => [for (var i = 0; i < capacity(z, r); i++) if (occupant(z, i) != null && unit(occupant(z, i)!, r) != null) unit(occupant(z, i)!, r)!];
  List<WWUnit> team(WWRules r) => units(0, r);

  bool allows(String t, int z) {
    if (z == 0 && wwPost(t) == WWPost.back) return !recruited.any((e) => wwPost(e) != WWPost.back);
    if (z == 1 && wwPost(t) == WWPost.field) return false;
    return true;
  }

  bool canPlace(String t, int z, int s) {
    final o = occupant(z, s);
    return allows(t, z) && (o == null || o == t || allows(o, zone(t)));
  }

  void place(String t, int z, int s, WWRules r) {
    if (!recruited.contains(t) || s < 0 || s >= capacity(z, r) || !canPlace(t, z, s)) return;
    final other = occupant(z, s);
    if (other != null) {
      spots[other] = spots[t]!;
    } else if (z == 2 && zone(t) != 2 && benchFree(r) <= 0) {
      return;
    }
    spots[t] = z * 10 + s;
  }

  int? upgradeCost(WWRules r) {
    final n = xpNeed(r);
    return n == null ? null : (n - (xp ?? 0)).clamp(0, 1 << 30);
  }

  int refreshPrice(WWRules r) => freeRefresh
      ? 0
      : (r.refreshCost + r.refreshStep * refreshes + (has('inflation') ? WWBalance.i('inflation') : 0) - (allGear.contains('coupon') ? WWBalance.current.item('coupon').toInt() : 0) - customRefreshOff)
          .clamp(0, 1 << 30);

  int? xpNeed(WWRules r) => level > r.levelCost.length ? null : r.levelCost[level - 1] * ((1 - upgradeOff) * 100).round() ~/ 100;

  void gainXP(int n, WWRules r) {
    xp = (xp ?? 0) + n;
    while (true) {
      final need = xpNeed(r);
      if (need == null || (xp ?? 0) < need) break;
      xp = (xp ?? 0) - need;
      level += 1;
    }
  }

  int sellPrice(String t, WWRules r) {
    final c = (word(t)?.level ?? 1).clamp(1, 6);
    return (r.price(c) * (copies[t] ?? 0) + 1) ~/ 2;
  }

  int sparePrice(String t, WWRules r) => (r.price((word(t)?.level ?? 1).clamp(1, 6)) + 1) ~/ 2;
  void sellSpare(String t, WWRules r) {
    if (spares(t, r) <= 0) return;
    gold += sparePrice(t, r);
    copies[t] = copies[t]! - 1;
  }

  void sell(String t, WWRules r) {
    if (!recruited.contains(t)) return;
    gold += sellPrice(t, r);
    unequip(t);
    recruited.remove(t);
    copies.remove(t);
    spots.remove(t);
    undrawn.add(t);
  }

  void upgrade(WWRules r) {
    final c = upgradeCost(r);
    if (c == null || gold < c) return;
    gold -= c;
    gainXP(c, r);
  }

  void refresh(WWRules r) {
    final price = refreshPrice(r);
    if (gold < price || locked) return;
    gold -= price;
    if (freeRefresh) {
      freeRefresh = false;
    } else {
      refreshes += 1;
    }
    deal(r);
  }

  void deal(WWRules r) {
    final used = <String>{};
    final out = <WWOffer>[];
    for (var x = 0; x < r.slots; x++) {
      var ups = recruited.where((t) => (copies[t] ?? 0) < r.starCopies.last && !suspended.contains(t) && !used.contains(t)).toList();
      final open = pool.map((w) => w.term).where((t) => undrawn.contains(t) && !used.contains(t)).toList();
      var nw = open.where((t) => !lastShelf.contains(t)).toList();
      if (nw.isEmpty) nw = open;
      final od = r.odds[(level - 1 + (promotion ? 1 : 0)).clamp(0, r.odds.length - 1)];
      var roll = rng.nextInt(od.fold(0, (a, b) => a + b));
      final force = took('scholar') && out.isEmpty;
      var idx = od.length;
      for (var k = 0; k < od.length; k++) {
        roll -= od[k];
        if (roll < 0) {
          idx = k;
          break;
        }
      }
      final want = 1 + (idx == od.length ? 0 : idx);
      final levels = <String, int>{};
      for (final w in pool) {
        levels.putIfAbsent(w.term, () => w.level);
      }
      final cands = [...ups, ...nw].where(levels.containsKey).map((t) => levels[t]!).toList();
      if (cands.isEmpty) continue;
      cands.sort((a, b) => (a - want).abs() != (b - want).abs() ? (a - want).abs().compareTo((b - want).abs()) : a.compareTo(b));
      final cost = cands.first;
      ups = ups.where((t) => levels[t] == cost).toList();
      nw = nw.where((t) => levels[t] == cost).toList();
      String term;
      bool isNew;
      if (ups.isNotEmpty && (force || rng.nextDouble() < (has('forgetting') ? WWBalance.v('forgetting') : r.upgradeShare) || nw.isEmpty)) {
        term = rng.pick(ups);
        isNew = false;
      } else if (nw.isNotEmpty) {
        term = rng.pick(nw);
        isNew = true;
      } else {
        continue;
      }
      used.add(term);
      out.add(WWOffer(nextID, term, isNew, const [0, 0, 1, 2, 2, 3][cost - 1], cost));
      nextID += 1;
    }
    shelf = out;
    shopItem = rng.pick(WWItem.normal);
    lastShelf = out.where((o) => o.isNew).map((o) => o.term).toSet();
  }

  bool buy(WWOffer o, WWRules r) {
    final price = r.price(o.cost);
    final k = shelf.indexWhere((e) => e.id == o.id && e.sold != true);
    if (gold < price || (needsRoom(o, r) && !hasRoom(r)) || k < 0) return false;
    gold -= price;
    shelf[k].sold = true;
    undrawn.remove(o.term);
    return true;
  }

  int pickType(String term, List<int> types) {
    final used = askLog?[term] ?? [];
    List<int> key(int a) => [a == asked?[term] ? 1 : 0, used.where((e) => e == a).length, a == lastType ? 1 : 0];
    var t = types[0];
    for (final a in types.skip(1)) {
      final x = key(a), y = key(t);
      for (var i = 0; i < 3; i++) {
        if (x[i] != y[i]) {
          if (x[i] < y[i]) t = a;
          break;
        }
      }
    }
    asked = {...?asked, term: t};
    askLog = {...?askLog, term: [...used, t]};
    lastType = t;
    return t;
  }

  void answer(WWOffer o, bool right, WWRules r) {
    if (!right) {
      gold += r.refund(o.cost);
      if (has('strict') && !noFine) gold = (gold - WWBalance.i('strictFine')).clamp(0, 1 << 30);
      suspended.add(o.term);
      for (final s in shelf) {
        if (s.term == o.term) s.sold = true;
      }
      return;
    }
    if (copies[o.term] == null) {
      spots[o.term] = freeSpot() ?? 29;
      recruited.add(o.term);
    }
    final c = (copies[o.term] ?? 0) + r.copiesOf(o.cost);
    copies[o.term] = c < r.starCopies.last ? c : r.starCopies.last;
  }

  // ───── 策略／裝備 ─────
  bool took(String s) => strategies?.contains(s) ?? false;
  int get picksLeft => node != 0 || stage == null ? 0 : (WWStage.at(stage!).tier == 6 ? 2 : 1) - (strategies?.length ?? 0);
  int get enemyDifficulty => (difficulty + (strategies ?? []).map(WWStrategy.shift).fold(0, (a, b) => a + b)).clamp(1, 1 << 30).toInt();
  List<WWCStrategy> get customStrategies => [for (final s in strategies ?? []) if (WWStrategy.custom(s) != null) WWStrategy.custom(s)!];
  List<WWGear> get customGear => [for (final g in allGear) if (WWItem.custom(g) != null) WWItem.custom(g)!];
  double get healthMult => (took('steady') ? WWBalance.v('steadyHealth') : 1) * customStrategies.fold(1.0, (a, s) => a * (s.health ?? 1));
  int get customStageGold => customStrategies.fold(0, (a, s) => a + (s.stageGold ?? 0)) + customGear.fold(0, (a, g) => a + (g.stageGold ?? 0));
  int get customRefreshOff => customGear.fold(0, (a, g) => a + (g.refreshOff ?? 0));
  int? get interestCap {
    final l = [if (took('gold')) WWBalance.i('goldCap'), ...customStrategies.map((s) => s.goldCap).whereType<int>()];
    return l.isEmpty ? null : l.reduce((a, b) => a > b ? a : b);
  }

  double get upgradeOff {
    final double x = (took('compound') ? WWBalance.v('compoundOff') : 0.0) + customStrategies.fold(0.0, (a, s) => a + (s.upgradeOff ?? 0));
    return x < 0.9 ? x.toDouble() : 0.9;
  }

  bool get noFine => took('steady') || customStrategies.any((s) => s.noFine == true);
  int stars(int c, WWRules r) => took('hell') ? WWBalance.list('hellStars').where((x) => c >= x).length : r.stars(c);

  void choose(String s, WWRules r) {
    if (picksLeft <= 0) return;
    strategies = [...?strategies, s];
    gold += WWBalance.i('strategyGold');
    if (s == 'hell') level = level > WWBalance.i('hellLevel') ? level : WWBalance.i('hellLevel');
    if (s == 'steady') health = (health * WWBalance.v('steadyHealth')).toInt();
    final c = WWStrategy.custom(s);
    if (c != null) {
      level = ((level > (c.level ?? 0)) ? level : c.level!).clamp(1, 6);
      gold += c.gold ?? 0;
      health = (health * (c.health ?? 1)).toInt();
    }
    if (recruited.isEmpty) {
      final c2 = pool.where((w) => wwPost(w.term) != WWPost.back).toList();
      if (c2.isNotEmpty) {
        var m = c2.first;
        for (final w in c2.skip(1)) {
          if (w.level < m.level) m = w;
        }
        undrawn.remove(m.term);
        recruited.add(m.term);
        copies[m.term] = 1;
        spots[m.term] = 20;
      }
    }
    deal(r);
  }

  List<String> get bag => items ?? [];
  List<String> gear(String t) => equipped?[t] ?? [];
  int slots(String t, WWRules r) => 3;
  List<String> get allGear => (equipped ?? {}).values.expand((e) => e).toList();
  void gain(String i) => items = [...bag, i];
  void equip(String i, String t, WWRules r) {
    final k = bag.indexOf(i);
    if (gear(t).length >= slots(t, r) || (i == 'myth' && gear(t).contains('myth')) || k < 0) return;
    items = [...bag]..removeAt(k);
    equipped = {...?equipped, t: [...gear(t), i]};
  }

  void unequip(String t) {
    items = [...bag, ...gear(t)];
    equipped?.remove(t);
  }

  void buyItem(WWRules r) {
    final i = shopItem;
    if (i == null || gold < WWItem.price(i)) return;
    gold -= WWItem.price(i);
    shopItem = null;
    gain(i);
  }

  void take(String? i) {
    if (i != null) {
      gain(i);
    } else {
      health = [maxHealth, health + (maxHealth * WWBalance.v('boxHeal')).toInt()].reduce((a, b) => a < b ? a : b);
    }
    box = null;
  }

  void purgeUnknown() {
    items = items?.where(WWItem.known).toList();
    equipped = equipped == null ? null : {for (final e in equipped!.entries) if (e.value.where(WWItem.known).isNotEmpty) e.key: e.value.where(WWItem.known).toList()};
    if (shopItem != null && !WWItem.known(shopItem!)) shopItem = null;
    final b = box?.where(WWItem.known).toList();
    if (b != null) box = b.isEmpty ? null : b;
    strategies = strategies?.where(WWStrategy.known).toList();
    final t = tacticOffer?.where(WWTactic.known).toList();
    if (t != null) tacticOffer = t.isEmpty ? null : t;
    plans = plans?.where((p) => WWTactic.known(p.tactic)).toList();
    final s = supplyOffer?.where((e) => WWItem.known(e.item)).toList();
    if (s != null) supplyOffer = s.isEmpty ? null : s;
  }

  // ───── 關卡 ─────
  int get maxHealth => (WWBalance.v('maxHealth') * healthMult).toInt();
  int get startHealth => stage != null && WWStage.at(stage!).tier >= WWBalance.i('lateTier') ? WWBalance.i('lateHealth') : maxHealth;
  bool get promotion => stage != null && WWStage.at(stage!).promotion;
  bool has(String a) => affixes?.contains(a) ?? false;

  void setUp(int i) {
    final s = WWStage.at(i);
    stage = i;
    affixes = rng.shuffled(wwAffixes).take(s.affixCount).toList();
    if (has('picky')) resist = rng.pick(['v', 'n', 'a', 'd']);
    health = s.promotion ? (startHealth * WWBalance.v('promoHealth')).toInt() : startHealth;
  }

  void prefer(List<WWWord> first, List<WWWord> words, WWRules r) {
    final mine = first.map((e) => e.term).toSet();
    final rest = rng.shuffled(words.where((w) => !mine.contains(w.term)));
    final ordered = [...rng.shuffled(first), ...rest];
    pool = [for (var k = 0; k < r.perLevel.length; k++) ...ordered.where((w) => w.level == k + 1).take(r.perLevel[k])];
    undrawn = pool.map((e) => e.term).toSet();
  }

  List<WWUnit> foes() {
    final out = WWBattle.foes(node, WWBattle.multiplier(enemyDifficulty), atk: WWBattle.atkMultiplier(enemyDifficulty));
    if (!WWBattle.rewardNodes.contains(WWBattle.source(node))) {
      final p = WWBattle.plane(node);
      for (final u in out) {
        u.hp *= p;
        u.atk *= p;
      }
    }
    if (WWBattle.source(node) != node) {
      for (final u in out) {
        u.hp *= WWBalance.v('encounterHp');
        u.atk *= WWBalance.v('encounterAtk');
      }
    }
    if (promotion && node == 12) {
      for (final u in out) {
        if (u.name == '頭目') u.hp *= WWBalance.v('promoBoss');
      }
    }
    const kinds = ['v', 'n', 'a', 'd'];
    for (var i = 0; i < out.length; i++) {
      out[i].weak = kinds[(i + node) % 4];
      out[i].eager = kinds[(i + node + 2) % 4];
    }
    return out;
  }

  // 遭遇事件
  void skipEncounter() => visited = node;
  void freeSwap() {
    freeRefresh = true;
    visited = node;
  }

  void bloodForGold() {
    final h = WWBalance.i('bloodHealth');
    if (health <= h) return;
    health -= h;
    gold += WWBalance.i('bloodGold');
    visited = node;
  }

  String? get sacrifice {
    if (recruited.isEmpty) return null;
    var m = recruited.last;
    for (final t in recruited.reversed) {
      if ((copies[t] ?? 0) < (copies[m] ?? 0)) m = t;
    }
    return m;
  }

  void offerUp() {
    final t = sacrifice;
    if (recruited.length <= 1 || t == null) return;
    unequip(t);
    recruited.remove(t);
    copies.remove(t);
    spots.remove(t);
    undrawn.add(t);
    gold += WWBalance.i('altarGold');
    gain(rng.pick(WWItem.normal));
    visited = node;
  }

  void betGold(bool right) {
    gold += right ? WWBalance.i('betPrize') : 0;
    visited = node;
  }

  void gamble(bool right, WWRules r) {
    if (right) {
      gain('myth');
    } else {
      health = (health - WWBalance.i('gambleLoss')).clamp(1, 1 << 30);
    }
    visited = node;
  }

  // 策略（投資）與補給
  void arrive(WWRules r) {
    for (final p in plans ?? []) {
      if (p.node == node) {
        final g = WWTactic.grant(p.tactic);
        if (g != null) gain(g);
      }
    }
    plans?.removeWhere((p) => p.node == node && WWTactic.grant(p.tactic) != null);
    if (eventNodes.contains(node) && !(tacticDone ?? []).contains(node)) {
      tacticOffer = rng.shuffled(WWTactic.allCases).take(3).toList();
      offerSupply(r);
    }
  }

  void takeTactic(String t) {
    if (tacticOffer == null) return;
    switch (t) {
      case 'cash': gold += WWBalance.i('tacticCash');
      case 'rush': level = (level + 1).clamp(1, 6);
      case 'crate': gain(rng.pick(WWItem.normal));
      case 'heal': health = [maxHealth, health + (maxHealth * WWBalance.v('tacticHeal')).toInt()].reduce((a, b) => a < b ? a : b);
      default:
        final c = WWTactic.custom(t);
        if (c != null) {
          gold += c.gold ?? 0;
          level = (level + (c.level ?? 0)).clamp(1, 6);
          health = [maxHealth, health + (maxHealth * (c.heal ?? 0)).toInt()].reduce((a, b) => a < b ? a : b);
          for (var i = 0; i < (c.crates ?? 0); i++) {
            gain(rng.pick(WWItem.normal));
          }
        }
        final n = WWTactic.target(t, node);
        if (n != null) plans = [...?plans, WWPlan(t, n)];
    }
    tacticDone = [...?tacticDone, node];
    tacticOffer = null;
  }

  void rerollTactic() {
    final rest = rng.shuffled(WWTactic.allCases.where((t) => !(tacticOffer ?? []).contains(t)));
    tacticOffer = rest.take(3).toList();
  }

  double get planAtk => (plans ?? []).where((p) => p.node == node).fold(0.0, (a, p) => a + (WWTactic.custom(p.tactic)?.atk ?? 0));
  bool hasPlan(String t) => plans?.any((p) => p.tactic == t && p.node == node) ?? false;

  void offerSupply(WWRules r) {
    final out = <WWSupply>[];
    final taken = <String>{};
    for (var x = 0; x < 3; x++) {
      final own = recruited.where((t) => !taken.contains(t)).toList();
      final open = pool.where((w) => undrawn.contains(w.term) && !taken.contains(w.term) && w.level <= (level > 2 ? level : 2)).map((w) => w.term).toList();
      final wantOwned = own.isNotEmpty && (rng.nextDouble() < WWBalance.v('supplyOwned') || open.isEmpty);
      final src = wantOwned ? own : open;
      final String? term = src.isNotEmpty ? rng.pick(src) : own.isNotEmpty ? rng.pick(own) : null;
      if (term == null) continue;
      final item = rng.pick(WWItem.normal);
      taken.add(term);
      out.add(WWSupply(term, item, recruited.contains(term)));
    }
    supplyOffer = out.isEmpty ? null : out;
  }

  void takeSupply(WWSupply s, WWRules r) {
    if (supplyOffer == null) return;
    if (copies[s.term] == null) {
      undrawn.remove(s.term);
      spots[s.term] = freeSpot() ?? 29;
      recruited.add(s.term);
      copies[s.term] = 1;
    } else {
      final c = (copies[s.term] ?? 0) + 1;
      copies[s.term] = c < r.starCopies.last ? c : r.starCopies.last;
    }
    if (gear(s.term).length < slots(s.term, r)) {
      equipped = {...?equipped, s.term: [...gear(s.term), s.item]};
    } else {
      gain(s.item);
    }
    supplyOffer = null;
  }

  // ───── 打完節點 ─────
  WWResult? advance(WWRules r) {
    if (cleared != null) return null;
    final isFinal = node == r.nodes.length - 1;
    final oldHealth = health;
    WWResult? result;
    final cap = interestCap;
    final interest = cap != null ? [cap, gold ~/ r.intPer * r.intGain].reduce((a, b) => a < b ? a : b) : r.interest(gold);
    var streakPay = 0, winPay = 0;
    int gain = r.nodeGold +
        interest +
        (took('scholar') ? WWBalance.i('scholarGold') : 0) +
        customStageGold +
        allGear.fold(0, (a, g) => a + (g == 'piggy' || g == 'vault' ? WWBalance.current.item(g).toInt() : 0));
    bool insure() {
      if (stage != null && WWStage.at(stage!).tier >= WWBalance.i('lateTier') && insured != true) {
        insured = true;
        health = 1;
        gain += WWBalance.i('insuranceGold');
        freeRefresh = true;
        return true;
      }
      return false;
    }

    if (r.nodes[node] == 'battle') {
      final mult = WWBattle.multiplier(enemyDifficulty);
      final squad = team(r);
      if (hasPlan('bossAtk')) {
        for (final u in squad) {
          u.atk *= 1 + WWBalance.v('tacticBoss');
        }
      }
      if (planAtk != 0) {
        for (final u in squad) {
          u.atk *= 1 + planAtk;
        }
      }
      final f = WWBattle.fight(squad, foes(), rng,
          foeShield: (WWBattle.shields[node] ?? 0) * 0.2 * mult * WWBattle.plane(node) * WWBattle.scale * WWBattle.power,
          support: units(1, r), limit: WWBattle.timeLimit(node), resist: resist, gale: has('gale'), foeCrit: has('foeCrit'));
      result = f;
      streak = f.win == lastWin ? streak + 1 : 1;
      lastWin = f.win;
      streakPay = r.streakGold(streak);
      gain += streakPay;
      if (!f.win) {
        health -= (WWBattle.damage[node] ?? 0) + WWBalance.i('survivorLoss') * f.survivors;
        if (health <= 0 && !insure()) {
          health = 0;
          cleared = false;
        }
      }
      if (f.win) health = [maxHealth, health + WWBalance.i('winHeal')].reduce((a, b) => a < b ? a : b);
      if (isFinal && f.win && f.hits.isNotEmpty && f.hits.last.limit - f.hits.last.clock >= 100) {
        health = [maxHealth, health + WWBalance.i('earlyHeal')].reduce((a, b) => a < b ? a : b);
      }
      if (isFinal && cleared == null) cleared = true;
    } else if (r.nodes[node] == 'encounter' && team(r).isNotEmpty && foes().isNotEmpty) {
      final squad = team(r), foeList = foes();
      final f = WWBattle.fight(squad, foeList, rng, support: units(1, r), limit: WWBattle.noLimit, resist: resist, gale: has('gale'), foeCrit: has('foeCrit'));
      final dead = [for (var k = 0; k < foeList.length; k++) k].where((k) {
        WWHit? h;
        for (final x in f.hits) {
          if (x.dst == squad.length + k) h = x;
        }
        return (h?.dstHP ?? foeList[k].hp) <= 0;
      }).length;
      final progress = f.win ? 1.0 : dead / (foeList.isEmpty ? 1 : foeList.length);
      f.progress = progress;
      result = f;
      var loss = f.win ? 0 : (WWBattle.damage[node - 1] ?? 0) + WWBalance.i('survivorLoss') * f.survivors;
      if (progress < WWBalance.v('encounterNeed')) loss += WWBalance.i('encounterLoss');
      if (loss > 0) {
        health -= loss;
        if (health <= 0 && !insure()) {
          health = 0;
          cleared = false;
        }
      }
    } else if (r.nodes[node] == 'reward' && team(r).isNotEmpty) {
      final f = WWBattle.fight(team(r), foes(), rng, support: units(1, r), limit: WWBattle.noLimit, resist: resist, gale: has('gale'), foeCrit: has('foeCrit'));
      result = f;
      if (f.win) {
        winPay = WWBattle.rewardGold * (hasPlan('rewardGold') ? 2 : 1);
        gain += winPay;
        health = [maxHealth, health + WWBalance.i('winHeal')].reduce((a, b) => a < b ? a : b);
      }
    }
    final other = gain - r.nodeGold - interest - streakPay - winPay;
    if (result != null) {
      result.income = <(String, int)>[('基礎獎勵', r.nodeGold), ('利息', interest), ('連勝／連敗', streakPay), ('獎勵關', winPay), ('其他', other)].where((e) => e.$2 > 0).toList();
      result.health = health;
      result.healthChange = health - oldHealth;
      result.level = level;
    }
    if (cleared != null) return result;
    this.gold += gain;
    node += 1;
    arrive(r);
    gainXP(WWBalance.i('nodeXP'), r);
    refreshes = 0;
    freeRefresh = (freeRefresh && insured == true && result?.win == false) || node == r.freeRefreshAtShop;
    if (locked) {
      locked = false;
    } else {
      deal(r);
    }
    return result;
  }

  // ───── 存檔 ─────
  Map<String, dynamic> toJson() => {
        'version': version, 'rng': {'state': rng.state}, 'difficulty': difficulty,
        'pool': pool.map((e) => e.toJson()).toList(), 'undrawn': undrawn.toList(), 'copies': copies, 'recruited': recruited,
        'suspended': suspended.toList(), 'lastShelf': lastShelf.toList(), 'shelf': shelf.map((e) => e.toJson()).toList(), 'locked': locked,
        'node': node, 'gold': gold, 'health': health, 'level': level, 'sinceUpgrade': sinceUpgrade, 'streak': streak,
        if (lastWin != null) 'lastWin': lastWin, 'refreshes': refreshes, 'freeRefresh': freeRefresh, 'nextID': nextID,
        if (cleared != null) 'cleared': cleared, if (asked != null) 'asked': asked, if (stage != null) 'stage': stage,
        if (lesson != null) 'lesson': lesson, if (practice != null) 'practice': practice, if (affixes != null) 'affixes': affixes, if (resist != null) 'resist': resist,
        if (insured != null) 'insured': insured, if (visited != null) 'visited': visited, if (xp != null) 'xp': xp,
        if (rerolled != null) 'rerolled': rerolled, if (strategies != null) 'strategies': strategies, if (items != null) 'items': items,
        if (equipped != null) 'equipped': equipped, if (shopItem != null) 'shopItem': shopItem, if (tacticOffer != null) 'tacticOffer': tacticOffer,
        if (tacticDone != null) 'tacticDone': tacticDone, if (plans != null) 'plans': plans!.map((e) => e.toJson()).toList(),
        if (supplyOffer != null) 'supplyOffer': supplyOffer!.map((e) => e.toJson()).toList(), if (askLog != null) 'askLog': askLog,
        if (lastType != null) 'lastType': lastType, if (box != null) 'box': box, 'spots': spots,
      };

  WordWarRun.fromJson(Map j)
      : rng = WWRandom(j['rng']['state']),
        difficulty = j['difficulty'],
        pool = [for (final e in j['pool']) WWWord.fromJson(e)],
        undrawn = Set<String>.from(j['undrawn']),
        gold = j['gold'] {
    version = j['version'] ?? 'm4';
    copies = Map<String, int>.from(j['copies'] ?? {});
    recruited = List<String>.from(j['recruited'] ?? []);
    suspended = Set<String>.from(j['suspended'] ?? []);
    lastShelf = Set<String>.from(j['lastShelf'] ?? []);
    shelf = [for (final e in j['shelf'] ?? []) WWOffer.fromJson(e)];
    locked = j['locked'] ?? false;
    node = j['node'] ?? 0;
    health = j['health'] ?? 100;
    level = j['level'] ?? 1;
    sinceUpgrade = j['sinceUpgrade'] ?? 0;
    streak = j['streak'] ?? 0;
    lastWin = j['lastWin'];
    refreshes = j['refreshes'] ?? 0;
    freeRefresh = j['freeRefresh'] ?? false;
    nextID = j['nextID'] ?? 0;
    cleared = j['cleared'];
    asked = (j['asked'] as Map?)?.cast<String, int>();
    stage = j['stage'];
    lesson = j['lesson'];
    practice = j['practice'];
    affixes = (j['affixes'] as List?)?.cast<String>();
    resist = j['resist'];
    insured = j['insured'];
    visited = j['visited'];
    xp = j['xp'];
    rerolled = j['rerolled'];
    strategies = (j['strategies'] as List?)?.cast<String>();
    items = (j['items'] as List?)?.cast<String>();
    equipped = (j['equipped'] as Map?)?.map((k, v) => MapEntry(k as String, List<String>.from(v)));
    shopItem = j['shopItem'];
    tacticOffer = (j['tacticOffer'] as List?)?.cast<String>();
    tacticDone = (j['tacticDone'] as List?)?.cast<int>();
    plans = (j['plans'] as List?)?.map((e) => WWPlan.fromJson(e)).toList();
    supplyOffer = (j['supplyOffer'] as List?)?.map((e) => WWSupply.fromJson(e)).toList();
    askLog = (j['askLog'] as Map?)?.map((k, v) => MapEntry(k as String, List<int>.from(v)));
    lastType = j['lastType'];
    box = (j['box'] as List?)?.cast<String>();
    spots = Map<String, int>.from(j['spots'] ?? {});
  }
}
