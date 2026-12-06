import SwiftUI
import Foundation

/// 裝備：單件單一主要效果；詞性適合的話效果 1.5 倍
struct WWItem: Hashable, Codable, RawRepresentable, CaseIterable {
    let rawValue: String
    /// 內建裝備的 id（make_update.py 會讀這一行）
    static let ids = "blade scope boots gloves shield charm piggy coupon notebook mistakes badgeV badgeN badgeA badgeD myth hammer rage hawk twin grail armor omni vault"
    init(unchecked id: String) { rawValue = id }
    /// 沒有這件裝備（沒下載過或已下架的更新包）就回 nil
    init?(rawValue: String) {
        guard Self.ids.split(separator: " ").contains(where: { $0 == rawValue }) || WWBalance.content.gear[rawValue] != nil else { return nil }
        self.rawValue = rawValue
    }
    init(from decoder: Decoder) throws { rawValue = try decoder.singleValueContainer().decode(String.self) }   // 舊存檔、下架的 id 都不能讓整局讀不回來
    func encode(to encoder: Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(rawValue) }

    static let blade = WWItem(unchecked: "blade"), scope = WWItem(unchecked: "scope"), boots = WWItem(unchecked: "boots"), gloves = WWItem(unchecked: "gloves")
    static let shield = WWItem(unchecked: "shield"), charm = WWItem(unchecked: "charm"), piggy = WWItem(unchecked: "piggy"), coupon = WWItem(unchecked: "coupon")
    static let notebook = WWItem(unchecked: "notebook"), mistakes = WWItem(unchecked: "mistakes"), myth = WWItem(unchecked: "myth")
    static let badgeV = WWItem(unchecked: "badgeV"), badgeN = WWItem(unchecked: "badgeN"), badgeA = WWItem(unchecked: "badgeA"), badgeD = WWItem(unchecked: "badgeD")
    static let hammer = WWItem(unchecked: "hammer"), rage = WWItem(unchecked: "rage"), hawk = WWItem(unchecked: "hawk"), twin = WWItem(unchecked: "twin")
    static let grail = WWItem(unchecked: "grail"), armor = WWItem(unchecked: "armor"), omni = WWItem(unchecked: "omni"), vault = WWItem(unchecked: "vault")

    static var builtIn: [WWItem] { ids.split(separator: " ").map { WWItem(unchecked: String($0)) } }
    /// 內建＋更新包新增的
    static var allCases: [WWItem] { builtIn + WWBalance.content.gearList.map { WWItem(unchecked: $0.id) } }
    static var normal: [WWItem] { allCases.filter { $0 != .myth } }
    var custom: WWContent.Gear? { WWBalance.content.gear[rawValue] }
    var known: Bool { WWItem(rawValue: rawValue) != nil }
    var name: String {
        ["blade": "利刃", "scope": "準星", "boots": "疾風靴", "gloves": "連擊手套", "shield": "鐵盾",
         "charm": "護符", "piggy": "存錢筒", "coupon": "折價券", "myth": "神話之書",
         "notebook": "熟能生巧", "mistakes": "錯題本", "badgeV": "動詞徽章", "badgeN": "名詞徽章", "badgeA": "形容徽章", "badgeD": "副詞徽章",
         "hammer": "重錘", "rage": "狂暴符", "hawk": "鷹眼", "twin": "雙刃", "grail": "聖杯", "armor": "重甲", "omni": "萬用徽章", "vault": "金庫"][rawValue] ?? custom?.name ?? "未知裝備"
    }
    /// 選擇頁用的圖示
    var symbol: String {
        ["blade": "bolt.fill", "scope": "scope", "boots": "figure.run", "gloves": "hand.raised.fill", "shield": "shield.fill",
         "charm": "heart.fill", "piggy": "banknote.fill", "coupon": "ticket.fill", "myth": "book.closed.fill",
         "notebook": "book.fill", "mistakes": "pencil.and.list.clipboard", "badgeV": "rosette", "badgeN": "rosette",
         "badgeA": "rosette", "badgeD": "rosette", "hammer": "hammer.fill", "rage": "flame.fill", "hawk": "eye.fill",
         "twin": "square.on.square", "grail": "trophy.fill", "armor": "lock.shield.fill", "omni": "star.circle.fill",
         "vault": "building.columns.fill"][rawValue] ?? custom?.symbol ?? "sparkles"
    }
    private func sec(_ k: String) -> Double { WWBalance.current.item(k) }
    private func sub(_ k: String) -> String { "\(Int((sec(k) * 100).rounded()))%" }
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
        case .badgeV, .badgeN, .badgeA, .badgeD: "裝備者加入\(["badgeV": "動詞", "badgeN": "名詞", "badgeA": "形容詞", "badgeD": "副詞"][rawValue]!)羈絆"
        case .piggy: "每過一關金幣 +\(Int(value))"
        case .coupon: "刷新費 -\(Int(value))"
        case .myth: "攻擊與生命 +\(p)（唯一裝備）"
        case .hammer: "攻擊 +\(p)，速度 -\(sub("hammerSpd"))"
        case .rage: "攻擊 +\(p)，生命 -\(sub("rageHp"))"
        case .hawk: "暴擊率 +\(p)，攻擊 -\(sub("hawkAtk"))"
        case .twin: "連擊率 +\(p)，攻擊 -\(sub("twinAtk"))"
        case .grail: "生命 +\(p)，速度 -\(sub("grailSpd"))"
        case .armor: "生命 +\(sub("armorHp"))，自帶護盾 \(Int(value))"
        case .omni: "裝備者加入動詞、名詞、形容詞、副詞羈絆"
        case .vault: "每過一關金幣 +\(Int(value))"
        default: custom?.effectText ?? "（需要更新才看得到）"
        }
    }
    var price: Int { WWBalance.current.itemPrices?[rawValue] ?? custom?.price ?? (self == .piggy || self == .coupon ? 4 : self == .omni || self == .vault ? 7 : 5) }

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
        case .hammer: u.atk *= 1 + v; u.spd *= 1 - sec("hammerSpd")
        case .rage: u.atk *= 1 + v; u.hp *= 1 - sec("rageHp")
        case .hawk: u.crit += v; u.atk *= 1 - sec("hawkAtk")
        case .twin: u.combo += v; u.atk *= 1 - sec("twinAtk")
        case .grail: u.hp *= 1 + v; u.spd *= 1 - sec("grailSpd")
        case .armor: u.hp *= 1 + sec("armorHp"); u.shield += v * WWBattle.scale
        case .omni: u.extra = (u.extra ?? []) + ["v", "n", "a", "d"]
        case .piggy, .coupon, .vault: break
        default: custom?.apply(to: &u)
        }
    }
}

/// 投資策略（開局 3 選 1；J6 選兩個）
struct WWStrategy: Hashable, Codable, RawRepresentable, CaseIterable {
    let rawValue: String
    static let ids = "gold compound bounty scholar hell steady"
    init(unchecked id: String) { rawValue = id }
    init?(rawValue: String) {
        guard Self.ids.split(separator: " ").contains(where: { $0 == rawValue }) || WWBalance.content.strategy[rawValue] != nil else { return nil }
        self.rawValue = rawValue
    }
    init(from decoder: Decoder) throws { rawValue = try decoder.singleValueContainer().decode(String.self) }
    func encode(to encoder: Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(rawValue) }
    static let gold = WWStrategy(unchecked: "gold"), compound = WWStrategy(unchecked: "compound"), bounty = WWStrategy(unchecked: "bounty")
    static let scholar = WWStrategy(unchecked: "scholar"), hell = WWStrategy(unchecked: "hell"), steady = WWStrategy(unchecked: "steady")
    static var allCases: [WWStrategy] { ids.split(separator: " ").map { WWStrategy(unchecked: String($0)) } + WWBalance.content.strategyList.map { WWStrategy(unchecked: $0.id) } }
    var custom: WWContent.Strategy? { WWBalance.content.strategy[rawValue] }
    var known: Bool { WWStrategy(rawValue: rawValue) != nil }

    var title: String {
        let n = { (k: String) in WWBalance.i(k) }
        return switch self {
        case .gold: "金幣大師：利息上限 \(n("goldCap"))"
        case .compound: "詞彙複利：升級費 -\(Int((WWBalance.v("compoundOff") * 100).rounded()))%"
        case .bounty: "雙倍懸賞：\(n("bountySeconds")) 秒內答對退 \(Int((WWBalance.v("bountyRefund") * 100).rounded()))%"
        case .scholar: "學霸的挑釁：難度 +\(n("scholarShift"))、每關 +\(n("scholarGold")) 金幣、必有升星題"
        case .hell: "地獄特訓班：難度 +\(n("hellShift"))、商店 Lv.\(n("hellLevel"))、升星 \(WWBalance.list("hellStars").map { "\(Int($0))" }.joined(separator: "／"))"
        case .steady: "穩健防禦：難度 \(n("steadyShift"))、生命 ×\(WWBalance.v("steadyHealth").formatted())、答錯不罰"
        default: custom?.title ?? "（需要更新才看得到）"
        }
    }
    var shift: Int { self == .scholar ? WWBalance.i("scholarShift") : self == .hell ? WWBalance.i("hellShift") : self == .steady ? WWBalance.i("steadyShift") : custom?.shift ?? 0 }
}

extension WordWarRun {
    func took(_ s: WWStrategy) -> Bool { strategies?.contains(s) ?? false }
    var picksLeft: Int {
        guard node == 0, let i = stage else { return 0 }
        return (WWStage.at(i).tier == 6 ? 2 : 1) - (strategies?.count ?? 0)
    }
    /// 敵人看的難度（投資策略會加減）
    var enemyDifficulty: Int { max(1, difficulty + (strategies ?? []).map(\.shift).reduce(0, +)) }
    /// 更新包新增的投資策略（已選的）
    var customStrategies: [WWContent.Strategy] { (strategies ?? []).compactMap(\.custom) }
    var customGear: [WWContent.Gear] { allGear.compactMap(\.custom) }
    /// 這一局生命上限的倍率（內建穩健防禦＋新增的）
    var healthMult: Double { (took(.steady) ? WWBalance.v("steadyHealth") : 1) * customStrategies.reduce(1) { $0 * ($1.health ?? 1) } }
    /// 每過一關額外的金幣（新增的策略與裝備）
    var customStageGold: Int { customStrategies.reduce(0) { $0 + ($1.stageGold ?? 0) } + customGear.reduce(0) { $0 + ($1.stageGold ?? 0) } }
    var customRefreshOff: Int { customGear.reduce(0) { $0 + ($1.refreshOff ?? 0) } }
    /// 利息上限：內建金幣大師與新增的取最大；都沒有就走規則表
    var interestCap: Int? { ([took(.gold) ? WWBalance.i("goldCap") : nil] + customStrategies.map(\.goldCap)).compactMap { $0 }.max() }
    var upgradeOff: Double { min(0.9, (took(.compound) ? WWBalance.v("compoundOff") : 0) + customStrategies.reduce(0) { $0 + ($1.upgradeOff ?? 0) }) }
    var noFine: Bool { took(.steady) || customStrategies.contains { $0.noFine == true } }
    func stars(_ copies: Int, _ r: WWRules) -> Int { took(.hell) ? WWBalance.list("hellStars").filter { Double(copies) >= $0 }.count : r.stars(copies) }

    mutating func choose(_ s: WWStrategy, rules r: WWRules) {
        guard picksLeft > 0 else { return }
        strategies = (strategies ?? []) + [s]
        gold += WWBalance.i("strategyGold")
        if s == .hell { level = max(level, WWBalance.i("hellLevel")) }
        if s == .steady { health = Int(Double(health) * WWBalance.v("steadyHealth")) }
        if let c = s.custom {
            level = min(6, max(level, c.level ?? 0)); gold += c.gold ?? 0
            health = Int(Double(health) * (c.health ?? 1))
        }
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
        guard gear(t).count < slots(t, r), !(i == .myth && gear(t).contains(.myth)), let k = bag.firstIndex(of: i) else { return }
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

extension WordWarRun {
    /// 讀到存檔後：更新包下架或沒下載的內容全部拿掉，免得出現「未知」的東西
    mutating func purgeUnknown() {
        items = items?.filter(\.known)
        equipped = equipped?.mapValues { $0.filter(\.known) }.filter { !$0.value.isEmpty }
        if let i = shopItem, !i.known { shopItem = nil }
        if let b = box?.filter(\.known) { box = b.isEmpty ? nil : b }
        strategies = strategies?.filter(\.known)
        if let t = tacticOffer?.filter(\.known) { tacticOffer = t.isEmpty ? nil : t }
        plans = plans?.filter { $0.tactic.known }
        if let s = supplyOffer?.filter({ $0.item.known }) { supplyOffer = s.isEmpty ? nil : s }
    }
}
