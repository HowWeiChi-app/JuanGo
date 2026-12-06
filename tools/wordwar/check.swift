// 跑法見 check.sh
import Foundation

struct Cases: Codable {
    struct Fight: Codable { var words: [WWWord]; var star, node, survivors: Int; var win: Bool }
    var fights: [Fight]
    var interest, streak, stars: [[Int]]
}

@main struct Check {
    static func main() throws {
        func load<T: Decodable>(_ path: String) throws -> T { try JSONDecoder().decode(T.self, from: Data(contentsOf: URL(filePath: path))) }
        let r: WWRules = try load("rules.json")
        let c: Cases = try load("cases.json")
        for p in c.interest { precondition(r.interest(on: p[0]) == p[1]) }
        for p in c.streak { precondition(r.streakGold(p[0]) == p[1]) }
        for p in c.stars { precondition(r.stars(p[0]) == p[1]) }
        var g = WWRandom(state: 1)
        for f in c.fights {
            let out = WWBattle.fight(f.words.map { WWUnit(word: $0, star: f.star) }, WWBattle.foes(node: f.node, mult: 0.05), rng: &g,
                                     foeShield: (WWBattle.shields[f.node] ?? 0) * WWBattle.scale, limit: WWBattle.timeLimit(node: f.node), pick: false)
            precondition(out.win == f.win && out.survivors == f.survivors, "fight node \(f.node): \(out.win) \(out.survivors)")
        }
        // 整局亂打 300 次：金幣不為負、一定結束、存檔讀回一致
        let words = (0..<200).map { WWWord(term: "word\($0)", pos: ["n.", "v.", "adj.", "adv."][$0 % 4], level: $0 % 6 + 1) }
        var wins = 0
        let sample = try JSONDecoder().decode(WWContent.self, from: Data(contentsOf: URL(filePath: "content_sample.json")))
        precondition(sample.isValid, "範例內容檔不合格")
        for pass in 0..<2 {
        if pass == 1 { wins = 0; WWBalance.pack = WWBalance.Pack(version: 1, content: sample); precondition(WWBalance.pack!.isValid) }
        for seed in 0..<300 {
            var run = WordWarRun(rules: r, difficulty: 1, words: words, seed: UInt64(seed))
            run.setUp(stage: seed % WWStage.all.count)
            run.choose(WWStrategy.allCases[seed % WWStrategy.allCases.count], rules: r)
            run.deal(r)
            for _ in 0..<13 where run.cleared == nil {
                run.upgrade(r)
                for o in run.shelf where run.shelf.contains(where: { $0.id == o.id }) {
                    if run.buy(o, rules: r) { run.answer(o, right: Int.random(in: 0..<4, using: &g) > 0, rules: r) }
                }
                run.buyItem(rules: r)
                for t in run.recruited { if let i = run.bag.first { run.equip(i, to: t, rules: r) } }
                if let b = run.box { run.take(b.first) }
                for t in run.recruited where run.zone(t) == 2 {
                    if let s = (0..<run.capacity(0, r)).first(where: { run.occupant(0, $0) == nil }) { run.place(t, zone: 0, slot: s, rules: r) }
                }
                precondition(run.benchFree(r) >= 0)
                if seed % 7 == 0, run.recruited.count > 2 { run.sell(run.recruited[0], rules: r) }
                run.refresh(r)
                _ = run.advance(r)
                precondition(run.gold >= 0 && run.health >= 0)
            }
            precondition(run.cleared != nil)
            let data = try JSONEncoder().encode(run)
            let back = try JSONDecoder().decode(WordWarRun.self, from: data)
            precondition(back.gold == run.gold)
            if run.cleared == true { wins += 1 }
        }
        }
        // 新增內容：效果真的生效；更新包下架後舊存檔讀得回來、未知 id 被拿掉
        precondition(WWItem.allCases.count == WWItem.builtIn.count + 1 && WWStrategy.allCases.count == 7 && WWTactic.allCases.count == 10)
        var u = WWUnit(name: "x", atk: 100, spd: 100, hp: 100)
        WWItem(rawValue: "sunblade")!.apply(to: &u)
        precondition(abs(u.atk - 130) < 1e-9 && abs(u.spd - 105) < 1e-9)
        var tr = WordWarRun(rules: r, difficulty: 1, words: words, seed: 5)
        tr.setUp(stage: 0); tr.choose(WWStrategy(rawValue: "tycoon")!, rules: r)
        precondition(tr.interestCap == 15 && tr.customStageGold == 2 && tr.enemyDifficulty == tr.difficulty + 3)
        tr.gain(WWItem(rawValue: "sunblade")!)
        tr.tacticOffer = [WWTactic(rawValue: "sunTraining")!]; tr.node = 2
        tr.takeTactic(WWTactic(rawValue: "sunTraining")!)
        precondition(tr.plans?.first?.node == 3)
        let saved = try JSONEncoder().encode(tr)
        WWBalance.pack = nil
        var old = try JSONDecoder().decode(WordWarRun.self, from: saved)
        old.purgeUnknown()
        precondition(old.bag.isEmpty && (old.strategies ?? []).isEmpty && (old.plans ?? []).isEmpty && WWItem(unchecked: "sunblade").name == "未知裝備")
        let a = try Data(contentsOf: URL(filePath: "rules.json")), b = try Data(contentsOf: URL(filePath: "../../ios/JuanGo/wordwar_rules.json"))
        precondition(a == b, "兩份規則檔不同")
        print("check ok，亂打通關 \(wins)/300")
    }
}
