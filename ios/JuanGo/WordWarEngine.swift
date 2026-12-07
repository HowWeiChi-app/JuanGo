import Foundation

// 字庫戰爭引擎：純邏輯，不碰 UI。規則同 tools/wordwar（economy.py、battle.py），cases.json 兩邊都要通過。

struct WWRules: Codable {
    struct Interest: Codable { var per, gain, cap: Int }
    struct Card: Codable { var price, copies, refund: Int }
    var startGold, nodeGold, refreshCost, refreshStep, freeRefreshAtShop, slots, poolSize, levelDiscountPerNode: Int
    var nodes: [String]
    var interest: Interest
    var streakBonus: [[Int]]
    var upgradeShare: Double
    var cards: [Card]
    var perLevel: [Int]
    var levelCost, population, starCopies: [Int]
    var odds: [[Int]]

    func interest(on gold: Int) -> Int { min(interest.cap, gold / interest.per * interest.gain) }
    func streakGold(_ n: Int) -> Int { streakBonus.filter { n >= $0[0] }.map { $0[1] }.max() ?? 0 }
    func stars(_ copies: Int) -> Int { starCopies.filter { copies >= $0 }.count }
}

struct WWRandom: RandomNumberGenerator, Codable {   // SplitMix64，存檔後接著抽
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

struct WWWord: Codable { var term, pos: String; var level: Int }

/// 上陣限制：每個字固定一種（用拼字算，不隨開局改變）。約場上 40%、後台 20%、都可 40%
/// 每五個字有一個拉條手（照字固定）
func WWPuller(_ term: String) -> Bool {
    term.utf8.reduce(UInt64(0xcbf29ce484222325)) { ($0 ^ UInt64($1)) &* 0x100000001b3 } >> 17 % 5 == 0
}

enum WWPost: String {
    case field = "場上", back = "後台", any = "場上/後台"
    init(_ term: String) {
        // FNV-1a；Swift 的 hashValue 每次開 App 都不同，不能用
        let h = term.utf8.reduce(UInt64(0xcbf29ce484222325)) { ($0 ^ UInt64($1)) &* 0x100000001b3 }
        self = [.field, .field, .back, .any, .any][Int((h >> 32) % 5)]
    }
}

struct WWUnit: Codable {
    var name: String
    var pos: String          // v n a d，其他為空字串
    var star: Int
    var atk, spd, hp: Double
    var level: Int?          // 單字級數＝費；敵人沒有
    var wave = 0
    var crit = 0.0, combo = 0.0, shield = 0.0   // 裝備加的
    var weak: String?, eager: String?   // 敵人屬性：被前者打到行動延後，被後者打到行動提前
    var puller: Bool?                   // 拉條手：出手後讓隊友提前行動
    var stackAtk = 0.0, stackHit = 0.0  // 疊層裝備：每層加多少攻擊
    var extra: [String]?                // 徽章：額外算進的詞性羈絆
    func counts(_ p: String) -> Bool { pos == p || extra?.contains(p) == true }

    init(name: String = "", pos: String = "", star: Int = 1, atk: Double, spd: Double, hp: Double) {
        (self.name, self.pos, self.star, self.atk, self.spd, self.hp) = (name, pos, star, atk, spd, hp)
    }

    /// 費＝單字級數，越高越強
    static func cost(_ level: Int) -> Double { WWBalance.list("costPower")[min(6, max(1, level)) - 1] }

    init(word w: WWWord, star: Int) {
        let n = w.term.count, g = w.level
        let vowels = w.term.lowercased().filter { "aeiou".contains($0) }.count
        let main = w.pos.split(separator: "/").first.map(String.init) ?? ""
        self.init(name: w.term, pos: ["v.": "v", "n.": "n", "adj.": "a", "adv.": "d"][main] ?? "", star: star,
                  atk: Double(80 + g * 15 + n * 4) * Self.cost(g) * WWBalance.list("starAtk")[star - 1] * WWBattle.scale * WWBattle.power,
                  spd: Double(max(80, 145 - n * 4 + vowels * 3)) * WWBalance.list("starSpd")[star - 1],
                  hp: Double(400 + g * 60 + n * 10) * Self.cost(g) * WWBalance.list("starHp")[star - 1] * WWBattle.scale)
        level = min(6, max(1, g))
    }
}

enum WWBattle {
    /// 攻擊、血量、護盾一起放大（刻意不取整數）
    static var scale: Double { WWBalance.v("scale") }
    /// 一波一波的 (數量, 血量, 攻擊, 是否頭目)；清完一波下一波才進場，頭目倒下就結束
    /// 數值可線上更新（WordWarBalance.swift）。0、3、7、11 是獎勵關：打不完也不扣生命
    static var power: Double { WWBalance.current.power }
    static let rewardNodes: Set<Int> = [0, 3, 7, 11]
    static var rewardGold: Int { WWBalance.current.rewardGold }
    static var shields: [Int: Double] { byNode(WWBalance.current.shields) }
    static var damage: [Int: Int] { byNode(WWBalance.current.damage) }
    private static func byNode<T>(_ d: [String: T]) -> [Int: T] { Dictionary(uniqueKeysWithValues: d.compactMap { k, v in Int(k).map { ($0, v) } }) }

    static var enemyGrowth: Double { WWBalance.current.enemyGrowth ?? 0.1 }
    static var allyGrowth: Double { WWBalance.current.allyGrowth ?? 0.04 }
    /// 每級敵人成長，以 J1-5＝1
    static func multiplier(difficulty d: Int) -> Double { (1 + enemyGrowth * Double(d - 1)) / (1 + enemyGrowth * 4) }
    /// 位面二 +5%、位面三 +10%
    static func plane(_ node: Int) -> Double { (WWBalance.current.planes ?? [1, 1.05, 1.1])[node < 5 ? 0 : node < 9 ? 1 : 2] }

    /// 攻擊倍率和血量分開：攻擊太低的話名詞護盾打不穿，角色等於無敵
    static func atkMultiplier(difficulty d: Int) -> Double { WWBalance.v("enemyAtk") * multiplier(difficulty: d) }

    /// 遭遇事件沒有自己的敵人表：借前一個一般對局（戰鬥節點）的，難度和位面加成照那一關算
    static func source(_ node: Int) -> Int { WordWarRun.eventNodes.contains(node) && WWBalance.current.enemies[String(node - 1)] != nil ? node - 1 : node }

    static func foes(node: Int, mult: Double, atk: Double? = nil) -> [WWUnit] {
        (WWBalance.current.enemies[String(source(node))] ?? []).enumerated().flatMap { k, wave in
            wave.flatMap { g in
                (0..<g.n).map { _ in
                    var u = WWUnit(name: g.boss ? "頭目" : "小怪", atk: g.atk * (atk ?? mult) * scale, spd: 100, hp: g.hp * (rewardNodes.contains(source(node)) ? 1 : mult))
                    u.wave = k
                    return u
                }
            }
        }
    }

    /// 一次攻擊；src、dst 是「我方在前、敵方在後」的索引
    struct Hit { var src, dst, amount: Int; var srcHP, dstHP: Double; var turn = 0; var clock = 0.0; var limit = 0.0; var av: [Int: Double] = [:]; var shields: [Int: Double] = [:]; var note: String? = nil; var energy: [Int: Double] = [:]; var reflected = 0; var queued: Int? = nil; var queuedNote: String? = nil; var shift: String? = nil; var crit = false; var lucky = false }
    struct Result { var progress: Double? = nil; var win: Bool; var survivors: Int; var actions: Int; var hits: [Hit]; var start: [Int: Double] = [:]; var limit = 0.0; var speed: [Int: Double] = [:]; var shields: [Int: Double] = [:]; var traits: [(name: String, pos: String)] = []; var income: [(name: String, gold: Int)] = []; var health = 0; var healthChange = 0; var level = 1 }
    /// 獎勵關不倒數：打到一方倒光（或行動次數上限）
    static let noLimit = 1_000_000.0
    /// 各位面倒數；時間到還有敵人算戰敗
    static func timeLimit(node: Int) -> Double { WWBalance.list("timeLimit")[node < 5 ? 0 : node < 9 ? 1 : 2] }

    private struct Fighter {
        var u: WWUnit; var side, i: Int
        var back = false, ready = false
        var own = 0
        var trait = 0          // 羈絆行動的等級；0＝一般單位
        var buff = 0.0, energy = 0.0, dealt = 0.0
        var charge = 0.0
        var acted = 0, struck = 0   // 疊層
        var hp, max, shield, spd, bonus, av: Double
    }

    static func fight(_ team: [WWUnit], _ foes: [WWUnit], rng: inout WWRandom, foeShield: Double = 0, support: [WWUnit] = [], limit: Double = 150, resist: String? = nil, gale: Bool = false, foeCrit: Bool = false, pick: Bool = true) -> Result {
        func tier(_ p: String) -> Int { min(3, (team + support).filter { $0.counts(p) }.count / 2) }
        let v = tier("v"), n = tier("n"), a = tier("a"), d = tier("d")
        let atkB = WWBalance.list("bondAtk")[v], combo = WWBalance.list("bondCombo")[v]
        let shieldV: Double = WWBalance.list("bondShield")[n] * scale
        let dr = WWBalance.list("bondDr")[n], reflect = WWBalance.list("bondReflect")[n]
        let crit = WWBalance.list("bondCrit")[a], critDmg = WWBalance.v("critBase") + WWBalance.list("bondCritDmg")[a]
        let spdB = WWBalance.list("bondSpd")[d], pull = WWBalance.list("bondPull")[d]
        let auras = Set(team.filter { $0.star == 4 && !$0.pos.isEmpty }.map(\.pos))
        var all: [Fighter] = team.enumerated().map { i, u in
            Fighter(u: u, side: 0, i: i, hp: u.hp, max: u.hp, shield: shieldV + u.shield, spd: u.spd * (1 + spdB),
                    bonus: atkB + (auras.contains(u.pos) ? WWBalance.v("auraBonus") : 0), av: 0)
        } + foes.enumerated().map { i, u in
            Fighter(u: u, side: 1, i: i, hp: u.hp, max: u.hp, shield: u.wave == 0 ? foeShield : 0, spd: u.spd, bonus: 0, av: 0)
        }
        // 後台排在最後：不會被打，蓄滿才排上行動條
        all += support.enumerated().map { i, u in
            Fighter(u: u, side: 0, i: team.count + i, back: true, hp: u.hp, max: u.hp, shield: 0, spd: u.spd * (1 + spdB), bonus: atkB, av: 0)
        }
        // 啟動的羈絆各有一個自己的行動條位置（不會被打）
        var traits: [(name: String, pos: String)] = []
        for (pos, level, name) in [("v", v, "動詞羈絆"), ("n", n, "名詞羈絆"), ("a", a, "形容羈絆"), ("d", d, "副詞羈絆")] where level > 0 {
            let members = (team + support).filter { $0.counts(pos) }
            let power = members.map(\.atk).reduce(0, +) / Double(max(1, members.count))
            var f = Fighter(u: WWUnit(name: name, pos: "", atk: power, spd: WWBalance.v("traitSpd"), hp: 1), side: 0,
                            i: team.count + foes.count + support.count + traits.count, back: true, hp: 1, max: 1, shield: 0,
                            spd: WWBalance.v("traitSpd"), bonus: 0, av: 0)
            f.ready = true; f.trait = level
            all.append(f)
            traits.append((name, pos))
        }
        for k in all.indices { all[k].av = 10000 / all[k].spd * (gale && all[k].side == 1 ? 1 - WWBalance.v("gale") : 1) }
        var clock = 0.0, nextRound = 100.0, acts = 0, ours = 0
        var hits: [Hit] = []
        func chance(_ p: Double) -> Bool { p > 0 && Double.random(in: 0..<1, using: &rng) < p }
        var wave = 0
        func alive(_ side: Int) -> [Int] { all.indices.filter { all[$0].side == side && all[$0].hp > 0 && !all[$0].back && (side == 0 || all[$0].u.wave == wave) } }
        let waves = foes.map(\.wave).max() ?? 0
        func bossDown() -> Bool { all.contains { $0.side == 1 && $0.u.name == "頭目" && $0.hp <= 0 } }
        // 在場上（沒倒、後台要蓄滿、敵人要輪到那一波）
        func present(_ k: Int) -> Bool {
            all[k].hp > 0 && (!all[k].back || all[k].ready) && (all[k].side == 0 || all[k].u.wave == wave)
        }

        // 還在行動條上的單位 → 還差多少行動值
        func gauge() -> [Int: Double] {
            Dictionary(uniqueKeysWithValues: all.indices.filter(present).map { ($0, all[$0].av) })
        }
        let start = gauge()
        func charges() -> [Int: Double] { Dictionary(uniqueKeysWithValues: all.indices.filter { all[$0].side == 0 && !all[$0].back }.map { ($0, all[$0].energy / 100) }) }
        func walls() -> [Int: Double] { Dictionary(uniqueKeysWithValues: all.indices.map { ($0, all[$0].shield) }) }
        let startShields = walls()
        let speed = Dictionary(uniqueKeysWithValues: all.indices.map { ($0, all[$0].spd) })
        // 倒數分段（每段 100）；場上死一人扣 20，但最多扣到這一段的 0
        var end = limit, fallen = 0
        func deadline() -> Double { end }
        func checkDeaths() {
            let n = all.filter { $0.side == 0 && !$0.back && $0.hp <= 0 }.count
            for _ in fallen..<max(fallen, n) {
                let left = end - clock
                if left > 0 { end -= min(20, left - ((left / 100).rounded(.up) - 1) * 100) }
            }
            fallen = n
        }
        var again: Int?          // 連擊：同一人插隊再行動一次
        while acts < 200 {
            let a0 = alive(0), a1 = alive(1)
            if bossDown() { break }
            if !a0.isEmpty && a1.isEmpty && wave < waves {   // 下一波進場
                wave += 1
                for k in alive(1) { all[k].av = 10000 / all[k].spd; all[k].shield = foeShield }
                // 行動條和護盾的快照補到上一下，畫面才看得到新的一波
                if !hits.isEmpty { hits[hits.count - 1].av = gauge(); hits[hits.count - 1].shields = walls() }
                continue
            }
            if a0.isEmpty || a1.isEmpty { return Result(win: !a0.isEmpty, survivors: a1.count, actions: acts, hits: hits, start: start, limit: limit, speed: speed, shields: startShields, traits: traits) }
            let live = all.indices.filter(present)
            // 大招滿了立即插隊放，不花行動值，也不影響原本排到的順序
            let burst = live.first { all[$0].side == 0 && !all[$0].back && all[$0].energy >= 100 }
            if let k = again, all[k].hp <= 0 { again = nil }
            let comboTurn = burst == nil ? again : nil
            if comboTurn != nil { again = nil }
            let s = burst ?? comboTurn ?? live.min { (all[$0].av, -all[$0].spd, all[$0].side, all[$0].i) < (all[$1].av, -all[$1].spd, all[$1].side, all[$1].i) }!
            let step = burst == nil && comboTurn == nil ? all[s].av : 0
            if step.rounded(.up) > (deadline() - clock).rounded(.up) { break }   // 和畫面一樣用進位後的數字比
            for k in live { all[k].av -= step }
            clock += step
            while clock >= nextRound {
                nextRound += 100
                for k in a0 { all[k].shield = max(all[k].shield, shieldV + all[k].u.shield) }
            }
            let mine = all[s].side == 0
            if all[s].trait > 0 {
                let level = all[s].trait, kind = traits[all[s].i - (team.count + foes.count + support.count)].pos
                let top = alive(0).max { (all[$0].dealt, all[$0].u.atk, -$0) < (all[$1].dealt, all[$1].u.atk, -$1) }!
                let first = hits.count
                func record(_ t: Int, _ amount: Int, _ note: String?) {
                    hits.append(Hit(src: s, dst: t, amount: amount, srcHP: all[s].hp, dstHP: max(0, all[t].hp), turn: acts, clock: clock, limit: deadline(), note: note))
                }
                // 名詞破盾、形容暴擊重擊、副詞三段追擊（動詞是下面的全體傷害）
                if pick && kind != "v" {
                    let base = all[s].u.atk * WWBalance.v("traitDamage") * Double(level)
                    func strike(_ t: Int, _ damage: Double, _ label: String, crit: Bool = false) {
                        let blocked = min(all[t].shield, damage)
                        all[t].shield -= blocked
                        all[t].hp -= damage - blocked
                        all[s].dealt += damage
                        hits.append(Hit(src: s, dst: t, amount: Int(damage), srcHP: all[s].hp, dstHP: max(0, all[t].hp), turn: acts, clock: clock, limit: deadline(), shift: label, crit: crit))
                    }
                    switch kind {
                    case "n":
                        if let t = alive(1).max(by: { all[$0].shield < all[$1].shield }) {
                            all[t].shield = 0
                            strike(t, base, "破盾")
                        }
                    case "a":
                        if let t = alive(1).max(by: { all[$0].hp < all[$1].hp }) { strike(t, base * WWBalance.v("strikeA"), "重擊", crit: true) }
                    default:
                        for _ in 0..<3 { if let t = alive(1).randomElement(using: &rng) { strike(t, base * WWBalance.v("strikeD"), "追擊") } }
                    }
                }
                switch kind {
                case "v":   // 羈絆傷害：打全部敵人
                    for t in alive(1) {
                        var amount = all[s].u.atk * WWBalance.v("traitDamage") * Double(level)
                        let total = amount
                        let blocked = min(all[t].shield, amount)
                        all[t].shield -= blocked; amount -= blocked
                        all[t].hp -= amount
                        all[s].dealt += total
                        record(t, Int(total), nil)
                    }
                case "n":   // 吃拐：傷害最高的人加攻
                    let x = WWBalance.list("traitBuff")[level - 1]
                    all[top].buff = x
                    record(top, 0, "攻擊 +\(Int((x * 100).rounded()))%")
                case "a":   // 傷害最高的人加速
                    let x = WWBalance.list("traitHaste")[level - 1]
                    let new = all[top].u.spd * (1 + spdB) * (1 + x)
                    all[top].av *= all[top].spd / new
                    all[top].spd = new
                    record(top, 0, "速度 +\(Int((x * 100).rounded()))%")
                default:    // 拉條；滿級全員立刻行動
                    if level >= 3 {
                        for t in alive(0) { all[t].av = 0; record(t, 0, "立刻行動") }
                    } else {
                        let x = WWBalance.list("traitPull")[level - 1]
                        all[top].av *= 1 - x
                        record(top, 0, "拉條 \(Int((x * 100).rounded()))%")
                    }
                }
                acts += 1
                all[s].av = 10000 / all[s].spd
                let g = gauge(), w = walls(), e = charges()
                for k in first..<hits.count { hits[k].av = g; hits[k].shields = w; hits[k].energy = e }
                continue
            }
            // 大招：充能滿了這次出手放大
            let ult = burst != nil
            if ult { all[s].energy = 0 }
            let extra = comboTurn != nil
            if !mine { all[s].own += 1 }
            let aoe = mine ? all[s].u.pos == "a" : all[s].u.name == "頭目" && all[s].own % WWBalance.i("bossAoeEvery") == 0
            let first = hits.count
            var shifted: Set<Int> = []   // 每次出手對同一個敵人只推一次
            for _ in 0..<1 {
                let targets = alive(1 - all[s].side)
                if targets.isEmpty || all[s].hp <= 0 || bossDown() { continue }
                // 真的分段打（不是連擊）：動詞七段、名詞六段、形容詞六段、副詞八段、頭目兩段，每段各自算暴擊和護盾
                let parts = (mine && pick ? WWBalance.posParts[all[s].u.pos] : nil) ?? (all[s].u.pos == "v" ? WWBalance.list("verbParts") : all[s].u.name == "頭目" ? WWBalance.list("bossParts") : [1.0])
                // 目標隨機；群攻每個人吃到的傷害上下浮動（pick＝false 只給固定案例比對用）
                let boss = mine ? targets.first { all[$0].u.name == "頭目" } : nil
                for t in aoe ? targets : [boss ?? (pick ? targets.randomElement(using: &rng)! : targets[0])] {
                    let swing = aoe && pick ? 1 + WWBalance.v("aoeSpread") * (Double.random(in: -1..<1, using: &rng)) : 1
                    // 分段傷害照傷害算：目標中途倒下，後面幾段一樣算進傷害
                    for part in parts where (pick || all[t].hp > 0) && all[s].hp > 0 {
                        var amount = all[s].u.atk * (1 + all[s].bonus + all[s].buff + all[s].u.stackAtk * Double(min(8, all[s].acted)) + all[s].u.stackHit * Double(min(10, all[s].struck))) * (ult ? WWBalance.v("ultPower") : 1) * (aoe ? 0.5 : 1) * swing * part * (mine && all[s].u.pos == resist ? 1 - WWBalance.v("picky") : 1)
                        var critical = false, lucky = false
                        // 我方傷害：基礎＋羈絆之後在範圍內抽，再看幸運和暴擊（兩個都中＝幸運暴擊）
                        if mine && pick {
                            amount *= 1 + WWBalance.damageSpread * Double.random(in: -1..<1, using: &rng)
                            if chance(WWBalance.luckyChance) { lucky = true; amount *= WWBalance.luckyPower }
                        }
                        // 敵人的傷害一樣在範圍內抽；有「致命突襲」詞條時敵人也可能暴擊
                        if !mine && pick {
                            amount *= 1 + WWBalance.damageSpread * Double.random(in: -1..<1, using: &rng)
                            if foeCrit && chance(WWBalance.v("foeCrit")) { critical = true; amount *= WWBalance.v("foeCritPower") }
                        }
                        if mine && chance(crit + all[s].u.crit + (pick ? WWBalance.baseCrit : 0)) {
                            critical = true
                            amount *= max(WWBalance.v("critBase"), critDmg)
                            if a >= 3, let low = a0.min(by: { all[$0].hp / all[$0].max < all[$1].hp / all[$1].max }), all[low].hp > 0 {
                                all[low].hp = min(all[low].max, all[low].hp + WWBalance.v("aHeal") * scale)
                            }
                        }
                        // 頭目把一小部分傷害分給還站著的小怪
                        let minions = mine && pick && all[t].u.name == "頭目" ? alive(1).filter { $0 != t } : []
                        let shared = minions.isEmpty ? 0 : amount * WWBalance.bossShare
                        amount -= shared
                        for m in minions {
                            let each = shared / Double(minions.count)
                            all[m].hp -= each
                            all[s].dealt += each
                            hits.append(Hit(src: s, dst: m, amount: Int(each), srcHP: max(0, all[s].hp), dstHP: max(0, all[m].hp), turn: acts, clock: clock, limit: deadline()))
                        }
                        var blocked = 0.0
                        if all[t].shield > 0 {
                            if all[t].side == 0 { amount *= 1 - dr }
                            let brk = mine && v >= 3 ? WWBalance.v("shieldBreak") : 1.0
                            blocked = min(all[t].shield, amount * brk)
                            all[t].shield -= blocked
                            amount -= blocked / brk
                        }
                        all[t].hp -= max(blocked > 0 ? 0 : 1, amount)
                        all[t].struck += 1
                        all[s].dealt += amount + blocked
                        if all[t].side == 0 { all[t].energy = min(100, all[t].energy + WWBalance.v("ultHit")) }
                        let back = reflect > 0 && all[t].side == 0 ? (amount + blocked) * reflect : 0
                        all[s].hp -= back
                        hits.append(Hit(src: s, dst: t, amount: Int(amount + blocked), srcHP: max(0, all[s].hp), dstHP: max(0, all[t].hp), turn: acts, clock: clock, limit: deadline(), reflected: Int(back), crit: critical, lucky: lucky))
                        let pos = all[s].u.pos
                        if mine && all[t].hp > 0 && !pos.isEmpty && (pos == all[t].u.weak || pos == all[t].u.eager) && shifted.insert(t).inserted {
                            let late = pos == all[t].u.weak
                            let step = 10000 / all[t].spd * WWBalance.shiftEnemy
                            all[t].av = max(0, all[t].av + (late ? step : -step))
                            hits[hits.count - 1].shift = late ? "延後" : "提前"
                        }
                    }
                }
            }
            // 拉條手：一般出手後，攻擊最高的另一位隊友提前行動
            if mine && !ult && !extra && !all[s].back && all[s].u.puller == true && all[s].hp > 0,
               let ally = alive(0).filter({ $0 != s }).max(by: { (all[$0].u.atk, -$0) < (all[$1].u.atk, -$1) }) {
                let x = WWBalance.pullAlly[all[s].u.star - 1]
                all[ally].av *= 1 - x
                hits.append(Hit(src: s, dst: ally, amount: 0, srcHP: all[s].hp, dstHP: all[ally].hp, turn: acts, clock: clock, limit: deadline(), shift: "拉條 \(Int((x * 100).rounded()))%"))
            }
            all[s].acted += 1
            checkDeaths()
            // 連擊出來的那次，照星級機率還能再連
            if mine && !ult && all[s].hp > 0 && chance(extra ? WWBalance.list("comboAgain")[all[s].u.star - 1] : combo + all[s].u.combo) { again = s }
            if mine && !all[s].back && !ult { all[s].energy = min(100, all[s].energy + WWBalance.v("ultGain")) }
            if first < hits.count && (ult || extra) { hits[first].note = ult ? "大招" : "連擊" }
            for k in first..<hits.count { hits[k].limit = end }
            // 這次行動結束後的行動條，掛在本回合每一下上
            defer {
                let g = gauge(), w = walls(), e = charges()
                // 下一個插隊的人（大招優先於連擊），畫面先插進行動條
                let full = all.indices.first { present($0) && all[$0].side == 0 && !all[$0].back && all[$0].energy >= 100 }
                let next = full ?? again.flatMap { all[$0].hp > 0 ? $0 : nil }
                for k in first..<hits.count { hits[k].av = g; hits[k].shields = w; hits[k].energy = e; hits[k].queued = next; hits[k].queuedNote = next == nil ? nil : full != nil ? "大招" : "連擊" }
            }
            acts += 1
            if ult { continue }
            if !extra { all[s].av = 10000 / all[s].spd }   // 連擊不花行動值
            if all[s].back {          // 出手一次就退回去重新蓄
                all[s].ready = false
                all[s].charge = 0
                continue
            }
            if mine {
                // 同詞性的場上角色每出手一次，後台蓄 1／後台人數
                for k in all.indices where all[k].back && !all[k].ready && all[s].u.counts(all[k].u.pos) && !all[k].u.pos.isEmpty {
                    all[k].charge += 1 / Double(support.count)
                    if all[k].charge > 0.999 { all[k].ready = true; all[k].av = 10000 / all[k].spd }
                }
            }
            if mine && !extra {
                all[s].av *= 1 - min(WWBalance.v("pullCap"), pull + (all[s].u.star == 4 ? WWBalance.v("auraPull") : 0))
                ours += 1
                if d >= 3 && ours % WWBalance.i("dEvery") == 0 {
                    for k in alive(1) { all[k].av += 10000 / all[k].spd * WWBalance.v("dDelay") }
                }
            }
        }
        let down = bossDown()
        let left = down ? 0 : alive(1).count
        return Result(win: (down || (left == 0 && wave == waves)) && !alive(0).isEmpty, survivors: left, actions: acts, hits: hits, start: start, limit: limit, speed: speed, shields: startShields, traits: traits)
    }
}

struct WWOffer: Codable, Identifiable {
    var id: Int
    var term: String
    var isNew: Bool
    var difficulty: Int      // 題目難度 0～3，由費決定
    var cost = 1
    var sold: Bool?      // 買走了：位置留空，不讓後面的遞補
}

struct WordWarRun: Codable {
    var version = "m4"
    var rng: WWRandom
    var difficulty: Int
    var pool: [WWWord]
    var undrawn: Set<String>
    var copies: [String: Int] = [:]
    var recruited: [String] = []     // 招募順序，抽題與排序用（字典沒有固定順序）
    var suspended: Set<String> = []
    var lastShelf: Set<String> = []
    var shelf: [WWOffer] = []
    var locked = false
    var node = 0                     // 目前節點索引
    var gold: Int
    var health = 100
    var level = 1
    var sinceUpgrade = 0
    var streak = 0
    var lastWin: Bool?
    var refreshes = 0                // 本關刷新次數
    var freeRefresh = false
    var nextID = 0
    var cleared: Bool?               // nil＝進行中
    var asked: [String: Int]?        // 每個字上次出的題型
    var stage: Int?                  // WWStage.all 的索引
    var lesson: Bool?                // 教學關：不記進度
    var practice: Bool?              // 離線模式開的局：只是練習，不記進度
    var affixes: [WWAffix]?
    var resist: String?              // 詞性偏食抽到的詞性
    var insured: Bool?               // 名刀保險用過了
    var visited: Int?                // 已處理過遭遇事件的節點
    var xp: Int?                     // 商店經驗：每過一關 +2，滿了自動升級
    var rerolled: String?            // 這一頁選擇已經刷新過
    var strategies: [WWStrategy]?
    var items: [WWItem]?             // 背包
    var equipped: [String: [WWItem]]?
    var shopItem: WWItem?
    var tacticOffer: [WWTactic]?     // 投資策略三選一
    var tacticDone: [Int]?
    var plans: [WWPlan]?             // 還沒到的策略
    var supplyOffer: [WWSupply]?     // 補給三選一
    var askLog: [String: [Int]]?     // 每個字問過的題型
    var lastType: Int?
    var box: [WWItem]?               // 待領的裝備箱
    var spots: [String: Int] = [:]   // 區 * 10 + 格；0 場上、1 後台、2 備戰席

    init(rules r: WWRules, difficulty: Int, words: [WWWord], seed: UInt64) {
        var g = WWRandom(state: seed)
        let mixed = words.shuffled(using: &g)
        pool = r.perLevel.enumerated().flatMap { k, n in mixed.filter { $0.level == k + 1 }.prefix(n) }
        rng = g
        self.difficulty = difficulty
        undrawn = Set(pool.map(\.term))
        gold = r.startGold
    }

    func word(_ term: String) -> WWWord? { pool.first { $0.term == term } }

    static let benchSlots = 8
    func zone(_ t: String) -> Int { (spots[t] ?? 20) / 10 }
    func capacity(_ z: Int, _ r: WWRules) -> Int { z == 0 ? r.population[level - 1] : z == 1 ? Int(WWBalance.list("backSlots")[level - 1]) : Self.benchSlots }
    func count(_ z: Int) -> Int { recruited.filter { zone($0) == z }.count }
    func occupant(_ z: Int, _ slot: Int) -> String? { recruited.first { spots[$0] == z * 10 + slot } }
    func freeSpot(_ r: WWRules) -> Int? {
        (0..<Self.benchSlots).first { occupant(2, $0) == nil }.map { 20 + $0 }
    }
    /// 三區都滿就不能再買新角色
    func hasRoom(_ r: WWRules) -> Bool { benchFree(r) > 0 }

    /// 還沒合成的重複卡：超過目前星級門檻的張數，各佔一格備戰席，不能上陣
    func spares(_ t: String, _ r: WWRules) -> Int {
        let c = copies[t] ?? 0
        let thresholds = took(.hell) ? WWBalance.list("hellStars").map { Int($0) } : r.starCopies
        return c - (thresholds.last { $0 <= c } ?? c)
    }
    func benchFree(_ r: WWRules) -> Int { Self.benchSlots - count(2) - recruited.reduce(0) { $0 + spares($1, r) } }
    /// 新角色、或買了不會馬上合成的重複卡，都要有空位
    func needsRoom(_ o: WWOffer, _ r: WWRules) -> Bool {
        let c = copies[o.term] ?? 0
        return o.isNew || stars(c + r.cards[o.cost - 1].copies, r) == stars(c, r)
    }

    func unit(_ t: String, _ r: WWRules) -> WWUnit? {
        word(t).map {
            var u = WWUnit(word: $0, star: max(1, stars(copies[t] ?? 0, r)))
            // 每級我方 +4%，J1-5＝1
            let boost = (1 + WWBattle.allyGrowth * Double(difficulty - 1)) / (1 + WWBattle.allyGrowth * 4)
            u.atk *= boost; u.hp *= boost
            if let stage { u.spd *= WWStage.at(stage).allySpd }
            if has(.longWord) && t.count >= WWBalance.i("longLetters") { u.spd *= 1 - WWBalance.v("longSlow") }
            for i in gear(t) { i.apply(to: &u) }
            u.puller = WWPuller(t) ? true : nil
            return u
        }
    }
    /// 照格子順序；場上第一個最先挨打
    func units(_ z: Int, _ r: WWRules) -> [WWUnit] {
        (0..<capacity(z, r)).compactMap { occupant(z, $0).flatMap { unit($0, r) } }
    }
    func team(_ r: WWRules) -> [WWUnit] { units(0, r) }

    /// 備戰席誰都能放。手上沒有任何能上場的角色時，後台限定也能上場，免得卡關
    func allows(_ t: String, zone z: Int) -> Bool {
        switch (z, WWPost(t)) {
        case (0, .back): !recruited.contains { WWPost($0) != .back }
        case (1, .field): false
        default: true
        }
    }
    func canPlace(_ t: String, zone z: Int, slot s: Int) -> Bool {
        allows(t, zone: z) && (occupant(z, s).map { $0 == t || allows($0, zone: zone(t)) } ?? true)
    }

    /// 放到任一格；那格有人就互換
    mutating func place(_ t: String, zone z: Int, slot s: Int, rules r: WWRules) {
        guard recruited.contains(t), s >= 0, s < capacity(z, r), canPlace(t, zone: z, slot: s) else { return }
        if let other = occupant(z, s) { spots[other] = spots[t] }
        else if z == 2 && zone(t) != 2 && benchFree(r) <= 0 { return }
        spots[t] = z * 10 + s
    }

    func upgradeCost(_ r: WWRules) -> Int? {
        xpNeed(r).map { max(0, $0 - (xp ?? 0)) }
    }

    func refreshPrice(_ r: WWRules) -> Int { freeRefresh ? 0 : max(0, r.refreshCost + r.refreshStep * refreshes + (has(.inflation) ? WWBalance.i("inflation") : 0) - (allGear.contains(.coupon) ? Int(WWBalance.current.item("coupon")) : 0) - customRefreshOff) }

    func xpNeed(_ r: WWRules) -> Int? {
        level > r.levelCost.count ? nil : r.levelCost[level - 1] * Int(((1 - upgradeOff) * 100).rounded()) / 100
    }

    mutating func gainXP(_ n: Int, _ r: WWRules) {
        xp = (xp ?? 0) + n
        while let need = xpNeed(r), (xp ?? 0) >= need { xp = (xp ?? 0) - need; level += 1 }
    }

    /// 賣出拿回一半（無條件進位）；裝備退回背包，字回到牌庫
    func sellPrice(_ t: String, _ r: WWRules) -> Int {
        let cost = min(6, max(1, word(t)?.level ?? 1))
        return (r.cards[cost - 1].price * (copies[t] ?? 0) + 1) / 2
    }
    /// 只賣一張還沒合成的重複卡，本尊不動
    func sparePrice(_ t: String, _ r: WWRules) -> Int { (r.cards[min(6, max(1, word(t)?.level ?? 1)) - 1].price + 1) / 2 }
    mutating func sellSpare(_ t: String, rules r: WWRules) {
        guard spares(t, r) > 0 else { return }
        gold += sparePrice(t, r)
        copies[t]! -= 1
    }
    mutating func sell(_ t: String, rules r: WWRules) {
        guard recruited.contains(t) else { return }
        gold += sellPrice(t, r)
        unequip(t)
        recruited.removeAll { $0 == t }; copies[t] = nil; spots[t] = nil; undrawn.insert(t)
    }

    mutating func upgrade(_ r: WWRules) {
        guard let c = upgradeCost(r), gold >= c else { return }
        gold -= c; gainXP(c, r)
    }

    mutating func refresh(_ r: WWRules) {
        let price = refreshPrice(r)
        guard gold >= price, !locked else { return }
        gold -= price
        if freeRefresh { freeRefresh = false } else { refreshes += 1 }
        deal(r)
    }

    mutating func deal(_ r: WWRules) {
        var used = Set<String>()
        var out: [WWOffer] = []
        for _ in 0..<r.slots {
            var ups = recruited.filter { (copies[$0] ?? 0) < r.starCopies.last! && !suspended.contains($0) && !used.contains($0) }
            let open = pool.map(\.term).filter { undrawn.contains($0) && !used.contains($0) }
            var new = open.filter { !lastShelf.contains($0) }
            if new.isEmpty { new = open }
            // 先依商店等級抽費用；那一費沒有字就找最近的
            let odds = min(r.odds.count - 1, level - 1 + (promotion ? 1 : 0))
            var roll = Int.random(in: 0..<r.odds[odds].reduce(0, +), using: &rng)
            let force = took(.scholar) && out.isEmpty
            let want = 1 + (r.odds[odds].firstIndex { roll -= $0; return roll < 0 } ?? 0)
            let levels = Dictionary(pool.map { ($0.term, $0.level) }) { a, _ in a }
            guard let cost = (ups + new).compactMap({ levels[$0] }).min(by: { (abs($0 - want), $0) < (abs($1 - want), $1) }) else { continue }
            ups = ups.filter { levels[$0] == cost }
            new = new.filter { levels[$0] == cost }
            let term: String, isNew: Bool
            if !ups.isEmpty && (force || Double.random(in: 0..<1, using: &rng) < (has(.forgetting) ? WWBalance.v("forgetting") : r.upgradeShare) || new.isEmpty) {
                term = ups.randomElement(using: &rng)!; isNew = false
            } else if let t = new.randomElement(using: &rng) {
                term = t; isNew = true
            } else { continue }
            used.insert(term)
            out.append(WWOffer(id: nextID, term: term, isNew: isNew, difficulty: [0, 0, 1, 2, 2, 3][cost - 1], cost: cost))
            nextID += 1
        }
        shelf = out
        shopItem = WWItem.normal.randomElement(using: &rng)
        lastShelf = Set(out.filter(\.isNew).map(\.term))
    }

    /// 付錢並拿走題卡；中途關掉 App 就當作沒了
    mutating func buy(_ o: WWOffer, rules r: WWRules) -> Bool {
        let price = r.cards[o.cost - 1].price
        guard gold >= price, !needsRoom(o, r) || hasRoom(r), let k = shelf.firstIndex(where: { $0.id == o.id && $0.sold != true }) else { return false }
        gold -= price
        shelf[k].sold = true
        undrawn.remove(o.term)
        return true
    }

    /// 同一個字不連續出同一種題型
    mutating func pickType(_ term: String, from types: [Int]) -> Int {
        // 這個字用得最少的題型優先，不連續同型，也盡量不跟上一題（任何字）同型
        let used = askLog?[term] ?? []
        let t = types.min { a, b in
            (a == asked?[term] ? 1 : 0, used.filter { $0 == a }.count, a == lastType ? 1 : 0) < (b == asked?[term] ? 1 : 0, used.filter { $0 == b }.count, b == lastType ? 1 : 0)
        } ?? types[0]
        asked = (asked ?? [:]).merging([term: t]) { $1 }
        askLog = (askLog ?? [:]).merging([term: used + [t]]) { $1 }
        lastType = t
        return t
    }

    mutating func answer(_ o: WWOffer, right: Bool, rules r: WWRules) {
        guard right else {
            gold += r.cards[o.cost - 1].refund
            if has(.strict) && !noFine { gold = max(0, gold - WWBalance.i("strictFine")) }
            suspended.insert(o.term)
            for k in shelf.indices where shelf[k].term == o.term { shelf[k].sold = true }
            return
        }
        if copies[o.term] == nil {
            spots[o.term] = freeSpot(r) ?? 29   // 買來先放備戰席
            recruited.append(o.term)
        }
        copies[o.term] = min(r.starCopies.last!, (copies[o.term] ?? 0) + r.cards[o.cost - 1].copies)
    }

    /// 打完目前節點：戰鬥、結算、進下一關的商店
    mutating func advance(_ r: WWRules) -> WWBattle.Result? {
        guard cleared == nil else { return nil }
        let isFinal = node == r.nodes.count - 1
        let oldHealth = health
        var result: WWBattle.Result?
        let interest = interestCap.map { min($0, gold / r.interest.per * r.interest.gain) } ?? r.interest(on: gold)
        var streakPay = 0, winPay = 0
        var gain = r.nodeGold + interest
            + (took(.scholar) ? WWBalance.i("scholarGold") : 0) + customStageGold + allGear.reduce(0) { $0 + ($1 == .piggy || $1 == .vault ? Int(WWBalance.current.item($1.rawValue)) : 0) }
        if r.nodes[node] == "battle" {
            let mult = WWBattle.multiplier(difficulty: enemyDifficulty)
            var squad = team(r)
            if hasPlan(.bossAtk) { for i in squad.indices { squad[i].atk *= 1 + WWBalance.v("tacticBoss") } }
            if planAtk != 0 { for i in squad.indices { squad[i].atk *= 1 + planAtk } }
            let f = WWBattle.fight(squad, foes(), rng: &rng,
                                   foeShield: (WWBattle.shields[node] ?? 0) * 0.2 * mult * WWBattle.plane(node) * WWBattle.scale * WWBattle.power, support: units(1, r), limit: WWBattle.timeLimit(node: node), resist: resist, gale: has(.gale), foeCrit: has(.foeCrit))
            result = f
            streak = f.win == lastWin ? streak + 1 : 1
            lastWin = f.win
            streakPay = r.streakGold(streak)
            gain += streakPay
            if !f.win {
                do {
                    health -= (WWBattle.damage[node] ?? 0) + WWBalance.i("survivorLoss") * f.survivors
                    if health <= 0 {
                        // 名刀保險：J5、J6 每局擋一次
                        if (stage.map { WWStage.at($0).tier >= WWBalance.i("lateTier") } ?? false) && insured != true { insured = true; health = 1; gain += WWBalance.i("insuranceGold"); freeRefresh = true }
                        else { health = 0; cleared = false }
                    }
                }
            }
            if f.win { health = min(maxHealth, health + WWBalance.i("winHeal")) }   // 戰鬥勝利回血
            // 最終頭目倒數還剩一輪（100）以上就打完：先回血再評級
            if isFinal && f.win, let h = f.hits.last, h.limit - h.clock >= 100 { health = min(maxHealth, health + WWBalance.i("earlyHeal")) }
            if isFinal && cleared == nil { cleared = true }   // 最終頭目輸了只扣血，還活著就算通關
        } else if r.nodes[node] == "encounter" && !team(r).isEmpty && !foes().isEmpty {
            // 遭遇事件選完後的一場小戰：敵人比獎勵關強很多，沒有額外獎勵，金幣在結算時發。
            // 進度（打掉敵人總血量的比例）沒到標準就多扣生命
            let squad = team(r), foeList = foes()
            var f = WWBattle.fight(squad, foeList, rng: &rng,
                                   support: units(1, r), limit: WWBattle.noLimit, resist: resist, gale: has(.gale), foeCrit: has(.foeCrit))
            // 進度＝打倒的敵人佔幾成（不看傷害）
            let dead = foeList.indices.filter { k in (f.hits.last { $0.dst == squad.count + k }?.dstHP ?? foeList[k].hp) <= 0 }.count
            let progress = f.win ? 1 : Double(dead) / Double(max(1, foeList.count))
            f.progress = progress
            result = f
            // 打輸要扣生命（比照前一場戰鬥的扣血加存活者），進度沒到標準再多扣
            var loss = f.win ? 0 : (WWBattle.damage[node - 1] ?? 0) + WWBalance.i("survivorLoss") * f.survivors
            if progress < WWBalance.v("encounterNeed") { loss += WWBalance.i("encounterLoss") }
            if loss > 0 {
                health -= loss
                if health <= 0 {
                    if (stage.map { WWStage.at($0).tier >= WWBalance.i("lateTier") } ?? false) && insured != true { insured = true; health = 1; gain += WWBalance.i("insuranceGold"); freeRefresh = true }
                    else { health = 0; cleared = false }
                }
            }
        } else if r.nodes[node] == "reward" && !team(r).isEmpty {
            let f = WWBattle.fight(team(r), foes(), rng: &rng,
                                   support: units(1, r), limit: WWBattle.noLimit, resist: resist, gale: has(.gale), foeCrit: has(.foeCrit))
            result = f
            if f.win { winPay = WWBattle.rewardGold * (hasPlan(.rewardGold) ? 2 : 1); gain += winPay; health = min(maxHealth, health + WWBalance.i("winHeal")) }
        }
        // 結算畫面用
        let other = gain - r.nodeGold - interest - streakPay - winPay
        result?.income = [("基礎獎勵", r.nodeGold), ("利息", interest), ("連勝／連敗", streakPay), ("獎勵關", winPay), ("其他", other)].filter { $0.1 > 0 }
        result?.health = health
        result?.healthChange = health - oldHealth
        result?.level = level
        guard cleared == nil else { return result }
        // 裝備改由補給節點和商店提供，不再開裝備箱
        gold += gain
        node += 1
        arrive(r)
        gainXP(WWBalance.i("nodeXP"), r)
        refreshes = 0
        freeRefresh = freeRefresh && insured == true && result?.win == false || node == r.freeRefreshAtShop
        if locked { locked = false } else { deal(r) }
        return result
    }
}
