import Foundation

/// 裝備：單件單一主要效果；詞性適合的話效果 1.5 倍
enum WWItem: String, Codable, CaseIterable {
    case blade, scope, boots, gloves, shield, charm, piggy, coupon, notebook, mistakes, badgeV, badgeN, badgeA, badgeD, myth
    static var normal: [WWItem] { allCases.filter { $0 != .myth } }
    var name: String {
        ["blade": "利刃", "scope": "準星", "boots": "疾風靴", "gloves": "連擊手套", "shield": "鐵盾",
         "charm": "護符", "piggy": "存錢筒", "coupon": "折價券", "myth": "神話之書",
         "notebook": "熟能生巧", "mistakes": "錯題本", "badgeV": "動詞徽章", "badgeN": "名詞徽章", "badgeA": "形容徽章", "badgeD": "副詞徽章"][rawValue]!
    }
    private var value: Double { WWBalance.current.item(rawValue) }
    var effect: String {
        let p = "\(Int((value * 100).rounded()))%", f = "\(WWBalance.current.item("fit").formatted()) 倍"
        return switch self {
        case .blade: "攻擊 +\(p)"
        case .scope: "暴擊率 +\(p)，形容詞 \(f)"
        case .boots: "速度 +\(p)，副詞 \(f)"
        case .gloves: "連擊率 +\(p)，動詞 \(f)"
        case .shield: "生命 +\(p)"
        case .charm: "自帶護盾，名詞 \(f)"
        case .notebook: "疊層：每次出手攻擊 +\(p)，最多 8 層"
        case .mistakes: "疊層：每次挨打攻擊 +\(p)，最多 10 層"
        case .badgeV, .badgeN, .badgeA, .badgeD: "羈絆人數也算一個\(["badgeV": "動詞", "badgeN": "名詞", "badgeA": "形容詞", "badgeD": "副詞"][rawValue]!)"
        case .piggy: "每過一關金幣 +\(Int(value))"
        case .coupon: "刷新費 -\(Int(value))"
        case .myth: "攻擊、生命 +\(p)"
        }
    }
    var price: Int { WWBalance.current.itemPrices?[rawValue] ?? (self == .piggy || self == .coupon ? 4 : 5) }

    func apply(to u: inout WWUnit) {
        let pos = u.pos, bonus = WWBalance.current.item("fit"), v = value
        let fit = { (p: String) in pos == p ? bonus : 1.0 }
        switch self {
        case .blade: u.atk *= 1 + v
        case .scope: u.crit += v * fit("a")
        case .boots: u.spd *= 1 + v * fit("d")
        case .gloves: u.combo += v * fit("v")
        case .shield: u.hp *= 1 + v
        case .charm: u.shield += v * WWBattle.scale * fit("n")
        case .myth: u.atk *= 1 + v; u.hp *= 1 + v
        case .notebook: u.stackAtk += v
        case .mistakes: u.stackHit += v
        case .badgeV, .badgeN, .badgeA, .badgeD:
            u.extra = (u.extra ?? []) + [["badgeV": "v", "badgeN": "n", "badgeA": "a", "badgeD": "d"][rawValue]!]
        case .piggy, .coupon: break
        }
    }
}

/// 投資策略（開局 3 選 1；J6 選兩個）
enum WWStrategy: String, Codable, CaseIterable {
    case gold, compound, bounty, scholar, hell, steady
    var title: String {
        let n = { (k: String) in WWBalance.i(k) }
        return switch self {
        case .gold: "金幣大師：利息上限 \(n("goldCap"))"
        case .compound: "詞彙複利：升級費 -\(Int((WWBalance.v("compoundOff") * 100).rounded()))%"
        case .bounty: "雙倍懸賞：\(n("bountySeconds")) 秒內答對退 \(Int((WWBalance.v("bountyRefund") * 100).rounded()))%"
        case .scholar: "學霸的挑釁：難度 +\(n("scholarShift"))、每關 +\(n("scholarGold")) 金幣、必有升星題"
        case .hell: "地獄特訓班：難度 +\(n("hellShift"))、商店 Lv.\(n("hellLevel"))、升星 \(WWBalance.list("hellStars").map { "\(Int($0))" }.joined(separator: "／"))"
        case .steady: "穩健防禦：難度 \(n("steadyShift"))、生命 ×\(WWBalance.v("steadyHealth").formatted())、答錯不罰"
        }
    }
    var shift: Int { self == .scholar ? WWBalance.i("scholarShift") : self == .hell ? WWBalance.i("hellShift") : self == .steady ? WWBalance.i("steadyShift") : 0 }
}

extension WordWarRun {
    func took(_ s: WWStrategy) -> Bool { strategies?.contains(s) ?? false }
    var picksLeft: Int {
        guard node == 0, let i = stage else { return 0 }
        return (WWStage.at(i).tier == 6 ? 2 : 1) - (strategies?.count ?? 0)
    }
    /// 敵人看的難度（投資策略會加減）
    var enemyDifficulty: Int { max(1, difficulty + (strategies ?? []).map(\.shift).reduce(0, +)) }
    func stars(_ copies: Int, _ r: WWRules) -> Int { took(.hell) ? WWBalance.list("hellStars").filter { Double(copies) >= $0 }.count : r.stars(copies) }

    mutating func choose(_ s: WWStrategy, rules r: WWRules) {
        guard picksLeft > 0 else { return }
        strategies = (strategies ?? []) + [s]
        gold += WWBalance.i("strategyGold")
        if s == .hell { level = max(level, WWBalance.i("hellLevel")) }
        if s == .steady { health = Int(Double(health) * WWBalance.v("steadyHealth")) }
        // 開局送一個最低費的單字
        if recruited.isEmpty, let t = pool.filter({ WWPost($0.term) != .back }).min(by: { $0.level < $1.level })?.term {
            undrawn.remove(t); recruited.append(t); copies[t] = 1; spots[t] = 20
        }
        deal(r)
    }

    // MARK: 裝備

    var bag: [WWItem] { items ?? [] }
    func gear(_ t: String) -> [WWItem] { equipped?[t] ?? [] }
    func slots(_ t: String, _ r: WWRules) -> Int { 3 }
    var allGear: [WWItem] { (equipped ?? [:]).values.flatMap { $0 } }

    mutating func gain(_ i: WWItem) { items = bag + [i] }
    mutating func equip(_ i: WWItem, to t: String, rules r: WWRules) {
        guard gear(t).count < slots(t, r), let k = bag.firstIndex(of: i) else { return }
        items!.remove(at: k)
        equipped = (equipped ?? [:]).merging([t: gear(t) + [i]]) { $1 }
    }
    mutating func unequip(_ t: String) {
        items = bag + gear(t)
        equipped?[t] = nil
    }
    mutating func buyItem(rules r: WWRules) {
        guard let i = shopItem, gold >= i.price else { return }
        gold -= i.price; shopItem = nil; gain(i)
    }

    /// 這個節點要不要開獎勵箱：獎勵關（1-1 以外）打完後 3 選 1
    mutating func offerBox(from list: [WWItem]) { box = Array(list.shuffled(using: &rng).prefix(3)) }
    mutating func take(_ i: WWItem?) {
        if let i { gain(i) } else { health = min(maxHealth, health + Int(Double(maxHealth) * WWBalance.v("boxHeal"))) }
        box = nil
    }
}
