// 字庫戰爭資料層：規則、亂數、平衡值、裝備、投資策略、關卡（對應 iOS WordWarBalance/Items/Stages）
import 'dart:convert';
import 'dart:io';
import 'ww_engine.dart';
import 'ww_run.dart' show WWTactic;

class WWRules {
  int startGold, nodeGold, refreshCost, refreshStep, freeRefreshAtShop, slots, poolSize, levelDiscountPerNode;
  List<String> nodes;
  int intPer, intGain, intCap;
  List<List<int>> streakBonus;
  double upgradeShare;
  List<List<int>> cards; // [price, copies, refund]
  List<int> perLevel, levelCost, population, starCopies;
  List<List<int>> odds;
  WWRules(Map j)
      : startGold = j['startGold'],
        nodeGold = j['nodeGold'],
        refreshCost = j['refreshCost'],
        refreshStep = j['refreshStep'],
        freeRefreshAtShop = j['freeRefreshAtShop'],
        slots = j['slots'],
        poolSize = j['poolSize'] ?? 70,
        levelDiscountPerNode = j['levelDiscountPerNode'] ?? 0,
        nodes = List<String>.from(j['nodes']),
        intPer = j['interest']['per'],
        intGain = j['interest']['gain'],
        intCap = j['interest']['cap'],
        streakBonus = [for (final e in j['streakBonus']) List<int>.from(e)],
        upgradeShare = (j['upgradeShare'] as num).toDouble(),
        cards = [for (final c in j['cards']) [c['price'] as int, c['copies'] as int, c['refund'] as int]],
        perLevel = List<int>.from(j['perLevel']),
        levelCost = List<int>.from(j['levelCost']),
        population = List<int>.from(j['population']),
        starCopies = List<int>.from(j['starCopies']),
        odds = [for (final e in j['odds']) List<int>.from(e)];

  int interest(int gold) => (gold ~/ intPer * intGain).clamp(0, intCap);
  int streakGold(int n) {
    var m = 0;
    for (final b in streakBonus) {
      if (n >= b[0] && b[1] > m) m = b[1];
    }
    return m;
  }

  int stars(int copies) => starCopies.where((c) => copies >= c).length;
  int price(int cost) => cards[cost - 1][0];
  int refund(int cost) => cards[cost - 1][2];
  int copiesOf(int cost) => cards[cost - 1][1];
}

/// SplitMix64；Dart 的 int 是 64 位元，乘法自然溢位
class WWRandom {
  int state;
  WWRandom(this.state);
  int next() {
    state += -7046029254386353131; // 0x9E3779B97F4A7C15
    var z = state;
    z = (z ^ (z >>> 30)) * -4658895280553007687; // 0xBF58476D1CE4E5B9
    z = (z ^ (z >>> 27)) * -7723592293110705685; // 0x94D049BB133111EB
    return z ^ (z >>> 31);
  }

  double nextDouble() => (next() >>> 11) / 9007199254740992.0;
  double range(double a, double b) => a + (b - a) * nextDouble();
  int nextInt(int n) => (next() >>> 1) % n;
  T pick<T>(List<T> l) => l[nextInt(l.length)];
  List<T> shuffled<T>(Iterable<T> it) {
    final l = it.toList();
    for (var i = l.length - 1; i > 0; i--) {
      final k = nextInt(i + 1);
      final t = l[i];
      l[i] = l[k];
      l[k] = t;
    }
    return l;
  }
}

class WWWord {
  String term, pos;
  int level;
  WWWord(this.term, this.pos, this.level);
  WWWord.fromJson(Map j) : this(j['term'], j['pos'] ?? '', j['level']);
  Map<String, dynamic> toJson() => {'term': term, 'pos': pos, 'level': level};
}

int fnv(String s) {
  var h = -3750763034362895579; // 0xcbf29ce484222325
  for (final b in utf8.encode(s)) {
    h = (h ^ b) * 0x100000001b3;
  }
  return h;
}

/// 每五個字有一個拉條手
bool wwPuller(String term) => (fnv(term) >>> 17) % 5 == 0;

/// 0 場上、1 後台、2 都可（對應 iOS WWPost）
enum WWPost { field, back, any }

WWPost wwPost(String term) => const [WWPost.field, WWPost.field, WWPost.back, WWPost.any, WWPost.any][((fnv(term) >>> 32) % 5)];
String wwPostName(WWPost p) => const {WWPost.field: '場上', WWPost.back: '後台', WWPost.any: '場上/後台'}[p]!;

class WWGroup {
  int n;
  double hp, atk;
  bool boss;
  WWGroup(this.n, this.hp, this.atk, [this.boss = false]);
}

class WWGear {
  String id, name;
  String? symbol, text;
  int price;
  double? atk, hp, spd, crit, combo, shield, stackAtk, stackHit;
  List<String>? badges;
  int? stageGold, refreshOff;
  WWGear(Map j)
      : id = j['id'],
        name = j['name'],
        symbol = j['symbol'],
        text = j['text'],
        price = j['price'],
        atk = (j['atk'] as num?)?.toDouble(),
        hp = (j['hp'] as num?)?.toDouble(),
        spd = (j['spd'] as num?)?.toDouble(),
        crit = (j['crit'] as num?)?.toDouble(),
        combo = (j['combo'] as num?)?.toDouble(),
        shield = (j['shield'] as num?)?.toDouble(),
        stackAtk = (j['stackAtk'] as num?)?.toDouble(),
        stackHit = (j['stackHit'] as num?)?.toDouble(),
        badges = (j['badges'] as List?)?.cast<String>(),
        stageGold = j['stageGold'],
        refreshOff = j['refreshOff'];
  void applyTo(WWUnit u) {
    u.atk *= 1 + (atk ?? 0);
    u.hp *= 1 + (hp ?? 0);
    u.spd *= 1 + (spd ?? 0);
    u.crit += crit ?? 0;
    u.combo += combo ?? 0;
    u.shield += (shield ?? 0) * WWBattle.scale;
    u.stackAtk += stackAtk ?? 0;
    u.stackHit += stackHit ?? 0;
    if (badges != null && badges!.isNotEmpty) u.extra = [...?u.extra, ...badges!];
  }

  String get effectText {
    if (text != null) return text!;
    String p(double x) => '${(x * 100).round()}%';
    final o = <String>[];
    for (final e in [('攻擊', atk), ('生命', hp), ('速度', spd)]) {
      final x = e.$2;
      if (x != null && x != 0) o.add('${e.$1} ${x > 0 ? '+' : ''}${p(x)}');
    }
    for (final e in [('暴擊率', crit), ('連擊率', combo)]) {
      final x = e.$2;
      if (x != null && x != 0) o.add('${e.$1} +${p(x)}');
    }
    if ((shield ?? 0) > 0) o.add('自帶護盾');
    if ((stackAtk ?? 0) > 0) o.add('每次出手攻擊 +${p(stackAtk!)}');
    if ((stackHit ?? 0) > 0) o.add('每次挨打攻擊 +${p(stackHit!)}');
    if (badges != null && badges!.isNotEmpty) o.add('加入羈絆');
    if ((stageGold ?? 0) != 0) o.add('每過一關金幣 +$stageGold');
    if ((refreshOff ?? 0) != 0) o.add('刷新費 -$refreshOff');
    return o.join('，');
  }
}

class WWCStrategy {
  String id, title;
  int? shift, goldCap, stageGold, level, gold;
  double? upgradeOff, health;
  bool? noFine;
  WWCStrategy(Map j)
      : id = j['id'],
        title = j['title'],
        shift = j['shift'],
        goldCap = j['goldCap'],
        stageGold = j['stageGold'],
        level = j['level'],
        gold = j['gold'],
        upgradeOff = (j['upgradeOff'] as num?)?.toDouble(),
        health = (j['health'] as num?)?.toDouble(),
        noFine = j['noFine'];
}

class WWCTactic {
  String id, text;
  int? gold, level, crates, grantAt, atkAt;
  double? heal, atk;
  String? grant;
  WWCTactic(Map j)
      : id = j['id'],
        text = j['text'],
        gold = j['gold'],
        level = j['level'],
        crates = j['crates'],
        grantAt = j['grantAt'],
        atkAt = j['atkAt'],
        heal = (j['heal'] as num?)?.toDouble(),
        atk = (j['atk'] as num?)?.toDouble(),
        grant = j['grant'];
}

/// 更新包新增內容
class WWContent {
  List<WWGear> items;
  List<WWCStrategy> strategies;
  List<WWCTactic> tactics;
  WWContent([this.items = const [], this.strategies = const [], this.tactics = const []]);
  WWContent.fromJson(Map j)
      : items = [for (final e in (j['items'] ?? [])) WWGear(e)],
        strategies = [for (final e in (j['strategies'] ?? [])) WWCStrategy(e)],
        tactics = [for (final e in (j['tactics'] ?? [])) WWCTactic(e)];
  WWGear? gear(String id) => items.cast<WWGear?>().firstWhere((g) => g!.id == id, orElse: () => null);
  WWCStrategy? strategy(String id) => strategies.cast<WWCStrategy?>().firstWhere((g) => g!.id == id, orElse: () => null);
  WWCTactic? tactic(String id) => tactics.cast<WWCTactic?>().firstWhere((g) => g!.id == id, orElse: () => null);

  bool get isValid {
    bool okId(String s) => s.isNotEmpty && s.length <= 24 && RegExp(r'^[A-Za-z0-9_]+$').hasMatch(s);
    bool small(double? x) => x == null || (x.isFinite && x >= -0.9 && x <= 20);
    if (items.length > 60 || strategies.length > 30 || tactics.length > 30) return false;
    final ids = [...items.map((e) => e.id), ...strategies.map((e) => e.id), ...tactics.map((e) => e.id)];
    for (final g in items) {
      if (!okId(g.id) || WWItem.builtInIds.contains(g.id) || g.name.isEmpty || g.name.length > 12 || g.price < 0 || g.price > 99) return false;
      if (![g.atk, g.hp, g.spd, g.crit, g.combo, g.stackAtk, g.stackHit].every(small)) return false;
      if (g.shield != null && (!g.shield!.isFinite || g.shield! < 0 || g.shield! > 10000)) return false;
      if (!(g.badges ?? []).every((b) => const ['v', 'n', 'a', 'd'].contains(b))) return false;
      if ((g.stageGold ?? 0).abs() > 50 || (g.refreshOff ?? 0).abs() > 50) return false;
    }
    for (final s in strategies) {
      if (!okId(s.id) || s.title.isEmpty || (s.shift ?? 0).abs() > 30 || (s.goldCap ?? 0) < 0 || (s.goldCap ?? 0) > 100) return false;
      if ((s.stageGold ?? 0).abs() > 50 || (s.level ?? 0) < 0 || (s.level ?? 0) > 6 || (s.gold ?? 0) < 0 || (s.gold ?? 0) > 100) return false;
      if ((s.upgradeOff ?? 0) < 0 || (s.upgradeOff ?? 0) > 0.9 || (s.health ?? 1) < 0.3 || (s.health ?? 1) > 5) return false;
    }
    for (final t in tactics) {
      if (!okId(t.id) || t.text.isEmpty || (t.gold ?? 0) < 0 || (t.gold ?? 0) > 100 || (t.level ?? 0) < 0 || (t.level ?? 0) > 6) return false;
      if ((t.crates ?? 0) < 0 || (t.crates ?? 0) > 5 || (t.grantAt ?? 1) < 0 || (t.grantAt ?? 1) > 3 || (t.atkAt ?? 2) < 0 || (t.atkAt ?? 2) > 3) return false;
      if ((t.heal ?? 0) < 0 || (t.heal ?? 0) > 1 || (t.atk ?? 0) < 0 || (t.atk ?? 0) > 5) return false;
      if (t.grant != null && gear(t.grant!) == null && !WWItem.builtInIds.contains(t.grant)) return false;
    }
    final builtin = {...WWStrategy.ids.split(' '), ...WWTactic.ids.split(' ')};
    return ids.toSet().length == ids.length &&
        strategies.every((s) => !builtin.contains(s.id)) &&
        tactics.every((s) => !builtin.contains(s.id));
  }
}

class WWBalance {
  double power;
  int rewardGold;
  Map<String, List<List<WWGroup>>> enemies;
  Map<String, double> shields;
  Map<String, int> damage;
  Map<String, double>? itemValues;
  Map<String, int>? itemPrices;
  double? enemyGrowth, allyGrowth;
  List<double>? planes;
  List<int>? floors, starts;
  /// J7 之後的大階（floors、start、affixCount、allySpd）：更新包有帶才開放
  List<Map<String, Object>>? extraTiers;
  Map<String, double>? extra;
  Map<String, List<double>>? lists;
  WWBalance(this.power, this.rewardGold, this.enemies, this.shields, this.damage);

  static const defaults = <String, double>{
    'earlyHeal': 40, 'goldCap': 10, 'compoundOff': 0.3, 'bountySeconds': 5, 'bountyRefund': 0.5, 'scholarShift': 5, 'scholarGold': 5, 'hellShift': 8,
    'hellLevel': 4, 'steadyShift': -3, 'steadyHealth': 1.25, 'strategyGold': 3, 'inflation': 1, 'strictFine': 2, 'forgetting': 0.3, 'longLetters': 8,
    'longSlow': 0.2, 'picky': 0.35, 'gale': 0.4, 'foeCrit': 0.25, 'critBase': 1.5, 'survivorLoss': 3, 'foeCritPower': 1.5, 'auraBonus': 0.1,
    'auraPull': 0.3, 'pullCap': 0.4, 'aHeal': 50, 'strikeA': 1.5, 'strikeD': 0.4, 'shieldBreak': 1.5, 'dEvery': 6, 'dDelay': 0.2, 'winHeal': 2, 'maxHealth': 100, 'lateHealth': 80, 'lateTier': 5, 'promoHealth': 0.7, 'promoBoss': 1.25,
    'boxHeal': 0.2, 'insuranceGold': 4, 'betCost': 3, 'betPrize': 9, 'bloodHealth': 10, 'bloodGold': 6, 'restHeal': 20, 'scrapGold': 5, 'altarGold': 3,
    'gambleLoss': 15, 'scale': 10.37, 'tacticCash': 10, 'encounterNeed': 0.25, 'encounterLoss': 15, 'encounterHp': 1.25, 'encounterAtk': 1.5,
    'tacticHeal': 0.25, 'tacticBoss': 0.25, 'supplyOwned': 0.2, 'enemyAtk': 0.275, 'aoeSpread': 0.25, 'damagePieces': 4, 'nodeXP': 2, 'ultGain': 25,
    'ultHit': 10, 'ultPower': 2.5, 'traitSpd': 80, 'traitDamage': 0.3, 'bossAoeEvery': 3, 'playTotalMs': 55000, 'playMinMs': 450, 'playMaxMs': 1200,
    'playExtraMs': 110, 'playFast': 2, 'shiftEnemy': 0.15, 'damageSpread': 0.1, 'baseCrit': 0.05, 'luckyChance': 0.1, 'luckyPower': 1.3, 'bossShare': 0.15,
  };
  static const defaultLists = <String, List<double>>{
    'comboAgain': [0.05, 0.1, 0.15, 0.15], 'bondAtk': [0, 0.15, 0.35, 0.6], 'bondCombo': [0, 0, 0.3, 0.6], 'bondShield': [0, 40, 100, 160],
    'bondDr': [0, 0, 0.2, 0.2], 'bondReflect': [0, 0, 0, 0.3], 'bondCrit': [0, 0.2, 0.4, 0.65], 'bondCritDmg': [0, 0.3, 0.7, 1.2],
    'bondSpd': [0, 0.15, 0.3, 0.5], 'bondPull': [0, 0, 0.1, 0.1], 'backSlots': [3, 3, 4, 4, 5, 6], 'hellStars': [1, 2, 3, 5], 'affixCount': [1, 1, 1, 2, 3, 4],
    'costPower': [0.8, 1, 1.2, 1.45, 1.7, 2], 'starAtk': [1, 1.6, 2.5, 4.2], 'starHp': [1, 1.8, 3.2, 5.5], 'starSpd': [1, 1.15, 1.3, 1.5],
    'timeLimit': [450, 375, 300], 'verbParts': [0.27, 0.32, 0.41], 'bossParts': [0.43, 0.57], 'traitBuff': [0.2, 0.3, 0.45],
    'traitHaste': [0.1, 0.15, 0.25], 'traitPull': [0.25, 0.4, 1.0], 'gradeHealth': [40, 70, 85, 100], 'gradeSteps': [1, 2, 3, 3, 3],
    'pullAlly': [0.2, 0.25, 0.35, 0.5], 'posV': [0.11, 0.12, 0.13, 0.14, 0.15, 0.16, 0.19], 'posN': [0.14, 0.15, 0.16, 0.17, 0.18, 0.2],
    'posA': [0.13, 0.15, 0.16, 0.17, 0.18, 0.21], 'posD': [0.1, 0.11, 0.12, 0.12, 0.13, 0.13, 0.14, 0.15],
  };
  static const defaultItems = <String, double>{
    'blade': 0.2, 'scope': 0.15, 'boots': 0.15, 'gloves': 0.15, 'shield': 0.25, 'charm': 100, 'piggy': 1, 'coupon': 1, 'myth': 0.25, 'notebook': 0.06,
    'mistakes': 0.05, 'fit': 1.5, 'hammer': 0.45, 'rage': 0.35, 'hawk': 0.3, 'twin': 0.25, 'grail': 0.5, 'armor': 60, 'vault': 2, 'hammerSpd': 0.1,
    'rageHp': 0.2, 'hawkAtk': 0.1, 'twinAtk': 0.15, 'grailSpd': 0.1, 'armorHp': 0.15,
  };

  factory WWBalance.builtIn() {
    WWGroup g(int n, double hp, double atk, [bool boss = false]) => WWGroup(n, hp, atk, boss);
    return WWBalance(2.1, 5, {
      '0': [[g(4, 5000, 80)]], '1': [[g(3, 17900, 80)]], '3': [[g(4, 5000, 90)]],
      '4': [[g(2, 17900, 80), g(1, 53600, 160, true)]], '5': [[g(4, 16100, 110)], [g(3, 14200, 110)]],
      '7': [[g(4, 5000, 120)]], '8': [[g(2, 26700, 120), g(1, 107000, 250, true)]],
      '9': [[g(5, 17900, 160)], [g(3, 17900, 160)]], '11': [[g(4, 5000, 160)]],
      '12': [[g(3, 26700, 170)], [g(1, 187400, 380, true)]],
    }, {'5': 80, '8': 150, '9': 150, '12': 250}, {'1': 6, '4': 12, '5': 10, '8': 20, '9': 15, '12': 30});
  }

  factory WWBalance.fromJson(Map j) {
    Map<String, double> dm(Map m) => {for (final e in m.entries) e.key as String: (e.value as num).toDouble()};
    final b = WWBalance(
      (j['power'] as num).toDouble(),
      j['rewardGold'],
      {
        for (final e in (j['enemies'] as Map).entries)
          e.key as String: [
            for (final w in e.value) [for (final g in w) WWGroup(g['n'], (g['hp'] as num).toDouble(), (g['atk'] as num).toDouble(), g['boss'] == true)]
          ]
      },
      dm(j['shields'] ?? {}),
      {for (final e in (j['damage'] ?? {}).entries) e.key as String: e.value as int},
    );
    if (j['itemValues'] != null) b.itemValues = dm(j['itemValues']);
    if (j['itemPrices'] != null) b.itemPrices = {for (final e in (j['itemPrices'] as Map).entries) e.key as String: e.value as int};
    b.enemyGrowth = (j['enemyGrowth'] as num?)?.toDouble();
    b.allyGrowth = (j['allyGrowth'] as num?)?.toDouble();
    b.planes = (j['planes'] as List?)?.map((e) => (e as num).toDouble()).toList();
    b.floors = (j['floors'] as List?)?.cast<int>();
    b.starts = (j['starts'] as List?)?.cast<int>();
    b.extraTiers = (j['extraTiers'] as List?)?.map((e) => (e as Map).cast<String, Object>()).toList();
    if (j['extra'] != null) b.extra = dm(j['extra']);
    if (j['lists'] != null) {
      b.lists = {for (final e in (j['lists'] as Map).entries) e.key as String: [for (final x in e.value) (x as num).toDouble()]};
    }
    return b;
  }

  static WWPack? pack;
  static WWBalance get current => pack?.balance ?? _built;
  static final _built = WWBalance.builtIn();
  static WWContent get content => pack?.content ?? WWContent();
  static double v(String k) => current.extra?[k] ?? defaults[k]!;
  static int i(String k) => v(k).toInt();
  static List<double> list(String k) => current.lists?[k] ?? defaultLists[k]!;
  double item(String k) => itemValues?[k] ?? defaultItems[k] ?? 0;

  static double get shiftEnemy => v('shiftEnemy');
  static double get damageSpread => v('damageSpread');
  static double get baseCrit => v('baseCrit');
  static double get luckyChance => v('luckyChance');
  static double get luckyPower => v('luckyPower');
  static double get bossShare => v('bossShare');
  static Map<String, List<double>> get posParts => {
        for (final p in ['v', 'n', 'a', 'd'])
          p: () {
            final l = list('pos${p.toUpperCase()}');
            final s = l.fold(0.0, (a, b) => a + b);
            return [for (final x in l) x / s];
          }()
      };
  static List<double> get pullAlly => list('pullAlly');
}

/// 下載的整包
class WWPack {
  int version;
  Map? rulesJson;
  WWRules? rules;
  WWBalance? balance;
  WWContent? content;
  WWPack(this.version, {this.rules, this.balance, this.content});
  factory WWPack.fromJson(Map j) => WWPack(j['version'],
      rules: j['rules'] == null ? null : WWRules(j['rules']),
      balance: j['balance'] == null ? null : WWBalance.fromJson(j['balance']),
      content: j['content'] == null ? null : WWContent.fromJson(j['content']))
    ..rulesJson = j['rules'];

  bool get isValid {
    final r = rules;
    if (r != null) {
      if (!(r.nodes.length == 13 && r.cards.length == 6 && r.perLevel.length == 6 && r.levelCost.length == 5 && r.population.length == 6 &&
          r.odds.length == 6 && r.odds.every((o) => o.length == 6 && o.fold(0, (a, b) => a + b) > 0) && r.starCopies.length == 4 && r.slots > 0 && r.intPer > 0)) {
        return false;
      }
    }
    if (content != null && !content!.isValid) return false;
    final b = balance;
    if (b != null) {
      if (!(b.power > 0 && ['1', '4', '5', '8', '9', '12'].every((k) => b.enemies[k]?.isNotEmpty == true))) return false;
      if (b.planes != null && !(b.planes!.length == 3 && b.planes!.every((x) => x > 0))) return false;
      if (b.floors != null && !(b.floors!.length == 6 && b.floors!.every((x) => x >= 1 && x <= 60))) return false;
      if (b.starts != null && !(b.starts!.length == 6 && b.starts!.every((x) => x > 0))) return false;
      final t = b.extraTiers;
      if (t != null &&
          !(t.length <= 4 &&
              t.every((x) {
                final f = x['floors'] as num? ?? 0, s = x['start'] as num? ?? 0, a = x['affixCount'] as num? ?? -1, v = x['allySpd'] as num? ?? 1;
                return f >= 1 && f <= 60 && s > 0 && a >= 0 && a <= 6 && v >= 0.5 && v <= 3;
              }))) {
        return false;
      }
      for (final e in (b.extra ?? {}).entries) {
        if (!(e.value.isFinite && e.value.abs() <= 100000 && (e.value >= 0 || e.key == 'steadyShift'))) return false;
      }
      for (final e in (b.lists ?? {}).entries) {
        final k = e.key, x = e.value;
        final okLen = k.endsWith('Parts')
            ? x.length >= 1 && x.length <= 6
            : k.startsWith('pos')
                ? x.length >= 1 && x.length <= 10 && x.fold(0.0, (a, c) => a + c) > 0
                : x.length == (WWBalance.defaultLists[k]?.length ?? x.length);
        if (!(okLen && x.every((y) => y.isFinite && y >= 0 && y <= 100000))) return false;
      }
      final ex = b.extra ?? {};
      if ((ex['bossAoeEvery'] ?? 1) < 1 || (ex['dEvery'] ?? 1) < 1 || (ex['traitSpd'] ?? 1) <= 0 || (ex['playFast'] ?? 1) < 1 || (ex['maxHealth'] ?? 1) < 1 || (ex['scale'] ?? 1) <= 0 || (ex['hellLevel'] ?? 1) > 6) return false;
      if ((b.enemyGrowth ?? 0) < 0 || (b.allyGrowth ?? 0) < 0) return false;
    }
    return true;
  }

  /// 讀檔（壞檔回 null）
  static WWPack? read(String path) {
    try {
      final p = WWPack.fromJson(jsonDecode(File(path).readAsStringSync()));
      return p.isValid ? p : null;
    } catch (_) {
      return null;
    }
  }
}

// ───────── 裝備 ─────────

class WWItem {
  static const ids = 'blade scope boots gloves shield charm piggy coupon notebook mistakes badgeV badgeN badgeA badgeD myth hammer rage hawk twin grail armor omni vault';
  static final builtInIds = ids.split(' ');
  static const _names = {
    'blade': '利刃', 'scope': '準星', 'boots': '疾風靴', 'gloves': '連擊手套', 'shield': '鐵盾', 'charm': '護符', 'piggy': '存錢筒', 'coupon': '折價券',
    'myth': '神話之書', 'notebook': '熟能生巧', 'mistakes': '錯題本', 'badgeV': '動詞徽章', 'badgeN': '名詞徽章', 'badgeA': '形容徽章', 'badgeD': '副詞徽章',
    'hammer': '重錘', 'rage': '狂暴符', 'hawk': '鷹眼', 'twin': '雙刃', 'grail': '聖杯', 'armor': '重甲', 'omni': '萬用徽章', 'vault': '金庫',
  };
  static const _icons = {
    'blade': 'bolt', 'scope': 'gps_fixed', 'boots': 'directions_run', 'gloves': 'back_hand', 'shield': 'shield', 'charm': 'favorite', 'piggy': 'savings',
    'coupon': 'confirmation_number', 'myth': 'menu_book', 'notebook': 'book', 'mistakes': 'checklist', 'hammer': 'hardware', 'rage': 'local_fire_department',
    'hawk': 'visibility', 'twin': 'content_copy', 'grail': 'emoji_events', 'armor': 'security', 'omni': 'stars', 'vault': 'account_balance',
  };
  static bool known(String id) => builtInIds.contains(id) || WWBalance.content.gear(id) != null;
  static List<String> get allCases => [...builtInIds, ...WWBalance.content.items.map((e) => e.id)];
  static List<String> get normal => allCases.where((e) => e != 'myth').toList();
  static WWGear? custom(String id) => WWBalance.content.gear(id);
  static String name(String id) => _names[id] ?? custom(id)?.name ?? '未知裝備';
  /// 圖示名稱（Material icon 名；badge 系列共用 military_tech）
  static String symbol(String id) => _icons[id] ?? (id.startsWith('badge') ? 'military_tech' : custom(id)?.symbol ?? 'auto_awesome');
  static double _sec(String k) => WWBalance.current.item(k);
  static String _sub(String k) => '${(_sec(k) * 100).round()}%';
  static String _fmt(double x) => x == x.roundToDouble() ? '${x.toInt()}' : '$x';
  static String effect(String id) {
    final v = WWBalance.current.item(id);
    final p = '${(v * 100).round()}%', f = '${_fmt(WWBalance.current.item('fit'))} 倍';
    switch (id) {
      case 'blade': return '攻擊 +$p';
      case 'scope': return '暴擊率 +$p，形容詞 $f';
      case 'boots': return '速度 +$p，副詞 $f';
      case 'gloves': return '連擊率 +$p，動詞 $f';
      case 'shield': return '生命 +$p';
      case 'charm': return '自帶護盾，名詞 $f';
      case 'notebook': return '疊層：每次出手攻擊 +$p，最多 8 層';
      case 'mistakes': return '疊層：每次挨打攻擊 +$p，最多 10 層';
      case 'badgeV': return '裝備者加入動詞羈絆';
      case 'badgeN': return '裝備者加入名詞羈絆';
      case 'badgeA': return '裝備者加入形容詞羈絆';
      case 'badgeD': return '裝備者加入副詞羈絆';
      case 'piggy': return '每過一關金幣 +${v.toInt()}';
      case 'coupon': return '刷新費 -${v.toInt()}';
      case 'myth': return '攻擊與生命 +$p（唯一裝備）';
      case 'hammer': return '攻擊 +$p，速度 -${_sub('hammerSpd')}';
      case 'rage': return '攻擊 +$p，生命 -${_sub('rageHp')}';
      case 'hawk': return '暴擊率 +$p，攻擊 -${_sub('hawkAtk')}';
      case 'twin': return '連擊率 +$p，攻擊 -${_sub('twinAtk')}';
      case 'grail': return '生命 +$p，速度 -${_sub('grailSpd')}';
      case 'armor': return '生命 +${_sub('armorHp')}，自帶護盾 ${v.toInt()}';
      case 'omni': return '裝備者加入動詞、名詞、形容詞、副詞羈絆';
      case 'vault': return '每過一關金幣 +${v.toInt()}';
    }
    return custom(id)?.effectText ?? '（需要更新才看得到）';
  }

  static int price(String id) =>
      WWBalance.current.itemPrices?[id] ?? custom(id)?.price ?? (id == 'piggy' || id == 'coupon' ? 4 : id == 'omni' || id == 'vault' ? 7 : 5);

  static void apply(String id, WWUnit u) {
    final pos = u.pos, bonus = WWBalance.current.item('fit'), v = WWBalance.current.item(id);
    double fit(String p) => pos == p ? bonus : 1.0;
    switch (id) {
      case 'blade': u.atk *= 1 + v;
      case 'scope': u.crit += v * fit('a');
      case 'boots': u.spd *= 1 + v * fit('d');
      case 'gloves': u.combo += v * fit('v');
      case 'shield': u.hp *= 1 + v;
      case 'charm': u.shield += v * WWBattle.scale * fit('n');
      case 'myth': u.atk *= 1 + v; u.hp *= 1 + v;
      case 'notebook': u.stackAtk += v;
      case 'mistakes': u.stackHit += v;
      case 'badgeV': u.extra = [...?u.extra, 'v'];
      case 'badgeN': u.extra = [...?u.extra, 'n'];
      case 'badgeA': u.extra = [...?u.extra, 'a'];
      case 'badgeD': u.extra = [...?u.extra, 'd'];
      case 'hammer': u.atk *= 1 + v; u.spd *= 1 - _sec('hammerSpd');
      case 'rage': u.atk *= 1 + v; u.hp *= 1 - _sec('rageHp');
      case 'hawk': u.crit += v; u.atk *= 1 - _sec('hawkAtk');
      case 'twin': u.combo += v; u.atk *= 1 - _sec('twinAtk');
      case 'grail': u.hp *= 1 + v; u.spd *= 1 - _sec('grailSpd');
      case 'armor': u.hp *= 1 + _sec('armorHp'); u.shield += v * WWBattle.scale;
      case 'omni': u.extra = [...?u.extra, 'v', 'n', 'a', 'd'];
      case 'piggy' || 'coupon' || 'vault': break;
      default: custom(id)?.applyTo(u);
    }
  }
}

class WWStrategy {
  static const ids = 'gold compound bounty scholar hell steady';
  static bool known(String id) => ids.split(' ').contains(id) || WWBalance.content.strategy(id) != null;
  static List<String> get allCases => [...ids.split(' '), ...WWBalance.content.strategies.map((e) => e.id)];
  static WWCStrategy? custom(String id) => WWBalance.content.strategy(id);
  static String title(String id) {
    int n(String k) => WWBalance.i(k);
    switch (id) {
      case 'gold': return '金幣大師：利息上限 ${n('goldCap')}';
      case 'compound': return '詞彙複利：升級費 -${(WWBalance.v('compoundOff') * 100).round()}%';
      case 'bounty': return '雙倍懸賞：${n('bountySeconds')} 秒內答對退 ${(WWBalance.v('bountyRefund') * 100).round()}%';
      case 'scholar': return '學霸的挑釁：難度 +${n('scholarShift')}、每關 +${n('scholarGold')} 金幣、必有升星題';
      case 'hell': return '地獄特訓班：難度 +${n('hellShift')}、商店 Lv.${n('hellLevel')}、升星 ${WWBalance.list('hellStars').map((e) => '${e.toInt()}').join('／')}';
      case 'steady': return '穩健防禦：難度 ${n('steadyShift')}、生命 ×${WWBalance.v('steadyHealth')}、答錯不罰';
    }
    return custom(id)?.title ?? '（需要更新才看得到）';
  }

  static int shift(String id) =>
      id == 'scholar' ? WWBalance.i('scholarShift') : id == 'hell' ? WWBalance.i('hellShift') : id == 'steady' ? WWBalance.i('steadyShift') : custom(id)?.shift ?? 0;
}

// ───────── 關卡與詞條 ─────────

class WWStage {
  int tier, floor, difficulty;
  bool promotion;
  WWStage(this.tier, this.floor, this.difficulty, [this.promotion = false]);
  static List<int> get floors => WWBalance.current.floors ?? [5, 8, 10, 12, 15, 20];
  static List<int> get starts => WWBalance.current.starts ?? [1, 10, 22, 36, 52, 71];
  /// 目前賽季（"2027-T1"，台灣時間）
  static String season = () {
    final t = DateTime.now().toUtc().add(const Duration(hours: 8));
    return '${t.year}-T${(t.month - 1) ~/ 4 + 1}';
  }();
  /// 今天（"2027-03-01"，台灣時間）
  static String get today => DateTime.now().toUtc().add(const Duration(hours: 8)).toIso8601String().substring(0, 10);
  /// 只在指定賽季開放（沒寫就一直開）；from 之前還不出現，讓 J7、J8 可以分段開
  static List<Map<String, Object>> get _extra =>
      [for (final x in WWBalance.current.extraTiers ?? const <Map<String, Object>>[]) if ((x['season'] == null || x['season'] == season) && ((x['from'] as String?) ?? '').compareTo(today) <= 0) x];
  static int get tiers => 6 + _extra.length;
  static List<WWStage> get all {
    final extra = _extra;
    final n = [...floors, for (final x in extra) (x['floors'] as num).toInt()];
    final s = [...starts, for (final x in extra) (x['start'] as num).toInt()];
    return [
      for (var t = 1; t <= n.length; t++) ...[
        for (var f = 1; f <= n[t - 1]; f++) WWStage(t, f, s[t - 1] + f - 1),
        WWStage(t, n[t - 1], s[t - 1] + n[t - 1] - 1, true),
      ]
    ];
  }
  static WWStage at(int i) {
    final a = all;
    return a[i.clamp(0, a.length - 1)];
  }

  static int unlockedAfter(int i, int steps) {
    final a = all;
    final g = a.asMap().entries.where((e) => e.key > i && e.value.promotion).map((e) => e.key).firstOrNull ?? a.length;
    return (i + steps) < g ? i + steps : g;
  }

  static (String, int) grade(int health, bool cleared) {
    if (!cleared || health <= 0) return ('C', 0);
    final k = WWBalance.list('gradeHealth').where((l) => health >= l).length;
    return (const ['B', 'A', 'S', 'SS', 'SSS'][k], WWBalance.list('gradeSteps')[k].toInt());
  }

  String get title => promotion ? 'J$tier 晉升賽' : 'J$tier-$floor';
  Map<String, Object>? get _own => tier > 6 && tier - 7 < _extra.length ? _extra[tier - 7] : null;
  int get affixCount => tier > 6 ? ((_own?['affixCount'] as num?)?.toInt() ?? 4) : WWBalance.list('affixCount')[tier - 1].toInt();
  /// 新大階可以另外給我方速度倍率
  double get allySpd => (_own?['allySpd'] as num?)?.toDouble() ?? 1;
}

const wwAffixes = ['inflation', 'strict', 'forgetting', 'longWord', 'picky', 'gale', 'foeCrit'];
String wwAffixTitle(String a) {
  int n(String k) => WWBalance.i(k);
  String p(String k) => '${(WWBalance.v(k) * 100).round()}%';
  switch (a) {
    case 'inflation': return '通貨膨脹：刷新費 +${n('inflation')}';
    case 'strict': return '嚴苛考官：答錯罰 ${n('strictFine')} 金幣';
    case 'forgetting': return '記憶衰退：升星題變少';
    case 'longWord': return '長字重壓：${n('longLetters')} 字母以上速度 -${p('longSlow')}';
    case 'picky': return '詞性偏食：一種詞性傷害 -${p('picky')}';
    case 'gale': return '疾風突襲：敵人開局提前 ${p('gale')}';
    default: return '致命突襲：敵人有 ${p('foeCrit')} 機率暴擊';
  }
}
