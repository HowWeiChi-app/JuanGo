import Foundation

/// 一個關卡：J1～J6 的常規層級，每大階最後接一場晉升賽
struct WWStage {
    var tier, floor, difficulty: Int
    var promotion = false

    static var floors: [Int] { WWBalance.current.floors ?? [5, 8, 10, 12, 15, 20] }
    private static var starts: [Int] { WWBalance.current.starts ?? [1, 10, 22, 36, 52, 71] }
    /// 目前賽季（"2027-T1"），遊戲畫面用伺服器時間更新
    nonisolated(unsafe) static var season: String = {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Taipei")!
        let d = c.dateComponents([.year, .month], from: Date())
        return "\(d.year!)-T\((d.month! - 1) / 4 + 1)"
    }()
    /// 今天（"2027-03-01"，台灣時間），和賽季一樣由伺服器時間更新
    nonisolated(unsafe) static var today = day(Date())
    static func day(_ d: Date) -> String {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Taipei")!
        let x = c.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", x.year!, x.month!, x.day!)
    }
    /// 只在指定賽季開放（沒寫就一直開）；from 之前還不出現，讓 J7、J8 可以分段開
    private static var extra: [WWBalance.ExtraTier] { (WWBalance.current.extraTiers ?? []).filter { ($0.season == nil || $0.season == season) && ($0.from ?? "") <= today } }
    /// J1～J6 固定；更新包帶 extraTiers 才開放 J7 之後
    static var tiers: ClosedRange<Int> { 1...(6 + extra.count) }
    /// 層數被線上更新改少時，舊索引不能超出範圍
    static func at(_ i: Int) -> WWStage { let a = all; return a[max(0, min(i, a.count - 1))] }
    static var all: [WWStage] { tiers.flatMap { t -> [WWStage] in
        let n = t > 6 ? extra[t - 7].floors : floors[t - 1], s = t > 6 ? extra[t - 7].start : starts[t - 1]
        return (1...n).map { WWStage(tier: t, floor: $0, difficulty: s + $0 - 1) }
            + [WWStage(tier: t, floor: n, difficulty: s + n - 1, promotion: true)]
    } }
    /// 通關後的進度：照評級跳 1～3 段，但不能越過下一場晉升賽
    static func unlocked(after i: Int, steps: Int) -> Int {
        let gate = all.indices.first { $0 > i && all[$0].promotion } ?? all.count
        return min(i + steps, gate)
    }
    /// 剩餘生命 → 評級和可跳段數；C 是沒通關
    static func grade(health: Int, cleared: Bool) -> (name: String, steps: Int) {
        guard cleared, health > 0 else { return ("C", 0) }
        let limits = WWBalance.list("gradeHealth")
        let k = limits.filter { Double(health) >= $0 }.count
        return (["B", "A", "S", "SS", "SSS"][k], Int(WWBalance.list("gradeSteps")[k]))
    }
    var title: String { promotion ? "J\(tier) 晉升賽" : "J\(tier)-\(floor)" }
    var affixCount: Int { tier > 6 ? (Self.extra[safe: tier - 7]?.affixCount ?? 4) : Int(WWBalance.list("affixCount")[tier - 1]) }
    /// 新大階可以另外給我方速度倍率
    var allySpd: Double { tier > 6 ? Self.extra[safe: tier - 7]?.allySpd ?? 1 : 1 }
    var levels: [String] { ["1", "2", "3", "4", "5", "6"] }
}

/// 負面詞條（限時類要等答題有計時才做）
enum WWAffix: String, Codable, CaseIterable {
    case inflation, strict, forgetting, longWord, picky, gale, foeCrit
    var title: String {
        let n = { (k: String) in WWBalance.i(k) }, p = { (k: String) in "\(Int((WWBalance.v(k) * 100).rounded()))%" }
        return switch self {
        case .inflation: "通貨膨脹：刷新費 +\(n("inflation"))"
        case .strict: "嚴苛考官：答錯罰 \(n("strictFine")) 金幣"
        case .forgetting: "記憶衰退：升星題變少"
        case .longWord: "長字重壓：\(n("longLetters")) 字母以上速度 -\(p("longSlow"))"
        case .picky: "詞性偏食：一種詞性傷害 -\(p("picky"))"
        case .gale: "疾風突襲：敵人開局提前 \(p("gale"))"
        case .foeCrit: "致命突襲：敵人有 \(p("foeCrit")) 機率暴擊"
        }
    }
}

extension WordWarRun {
    var maxHealth: Int { Int(WWBalance.v("maxHealth") * healthMult) }
    /// J5、J6 開局只有 80
    var startHealth: Int { stage.map { WWStage.at($0).tier >= WWBalance.i("lateTier") ? WWBalance.i("lateHealth") : maxHealth } ?? maxHealth }
    var promotion: Bool { stage.map { WWStage.at($0).promotion } ?? false }
    func has(_ a: WWAffix) -> Bool { affixes?.contains(a) ?? false }

    mutating func setUp(stage i: Int) {
        let s = WWStage.at(i)
        stage = i
        affixes = Array(WWAffix.allCases.shuffled(using: &rng).prefix(s.affixCount))
        if has(.picky) { resist = ["v", "n", "a", "d"].randomElement(using: &rng) }
        health = s.promotion ? Int(Double(startHealth) * WWBalance.v("promoHealth")) : startHealth
    }

    /// 個人複習牌庫：每一費先放指定的字
    mutating func prefer(_ first: [WWWord], from words: [WWWord], rules r: WWRules) {
        let mine = Set(first.map(\.term))
        let rest = words.filter { !mine.contains($0.term) }.shuffled(using: &rng)
        let ordered = first.shuffled(using: &rng) + rest
        pool = r.perLevel.enumerated().flatMap { k, n in ordered.filter { $0.level == k + 1 }.prefix(n) }
        undrawn = Set(pool.map(\.term))
    }

    /// 本關敵人；晉升賽最後的頭目血量 +25%
    func foes() -> [WWUnit] {
        var out = WWBattle.foes(node: node, mult: WWBattle.multiplier(difficulty: enemyDifficulty),
                                atk: WWBattle.atkMultiplier(difficulty: enemyDifficulty))
        if !WWBattle.rewardNodes.contains(WWBattle.source(node)) {
            let p = WWBattle.plane(node)
            for i in out.indices { out[i].hp *= p; out[i].atk *= p }
        }
        // 遭遇戰（借獎勵關的敵人表）：血量和攻擊大幅提高
        if WWBattle.source(node) != node {
            for i in out.indices { out[i].hp *= WWBalance.v("encounterHp"); out[i].atk *= WWBalance.v("encounterAtk") }
        }
        if promotion && node == 12 { for i in out.indices where out[i].name == "頭目" { out[i].hp *= WWBalance.v("promoBoss") } }
        let kinds = ["v", "n", "a", "d"]
        for i in out.indices {   // 屬性照位置和節點固定，開打前看得到
            out[i].weak = kinds[(i + node) % 4]
            out[i].eager = kinds[(i + node + 2) % 4]
        }
        return out
    }

    // MARK: 遭遇事件（每個節點只能選一次）

    mutating func skipEncounter() { visited = node }
    mutating func freeSwap() { freeRefresh = true; visited = node }
    mutating func bloodForGold() { let h = WWBalance.i("bloodHealth"); guard health > h else { return }; health -= h; gold += WWBalance.i("bloodGold"); visited = node }
    /// 星數最低、最晚招募的角色換金幣；那個字回到牌庫
    var sacrifice: String? { recruited.reversed().min { (copies[$0] ?? 0) < (copies[$1] ?? 0) } }
    mutating func offerUp() {
        guard recruited.count > 1, let t = sacrifice else { return }
        unequip(t)
        recruited.removeAll { $0 == t }; copies[t] = nil; spots[t] = nil; undrawn.insert(t)
        gold += WWBalance.i("altarGold"); if let i = WWItem.normal.randomElement(using: &rng) { gain(i) }
        visited = node
    }
    mutating func betGold(right: Bool) { gold += right ? WWBalance.i("betPrize") : 0; visited = node }
    mutating func gamble(right: Bool, rules r: WWRules) {
        if right { gain(.myth) }
        else { health = max(1, health - WWBalance.i("gambleLoss")) }
        visited = node
    }
}

private extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
