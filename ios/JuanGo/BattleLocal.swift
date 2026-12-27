import Foundation
import SwiftData

/// 本機電腦對手（錄 demo 影片用，只在 Debug 版）。啟動參數 `-localBot YES`：不用登入、不連網，
/// 建立房間 → 加入電腦 → 開始，題目、選項和電腦的作答都固定，每次跑出來一樣。流程見 tools/demo。
enum LocalBattle {
    /// 離線模式：連不上伺服器時玩家選的；對手是電腦，題目來自內建字典
    nonisolated(unsafe) static var offline = false
    static var on: Bool { offline || UserDefaults.standard.bool(forKey: "localBot") }
    static let matchID = "local-bot"
    static let code = "K7Q3"
    private static var roundMs: Double { BattleBalance.current.roundMs }

    @MainActor private static var didReset = false
    /// `-resetDemo YES`：清掉單字和紀錄，讓每次錄影從同一個畫面開始。只有 .demo 版會做，平常用的捲字不受影響。
    @MainActor
    static func resetDemoData(_ ctx: ModelContext) {
        // 登入帳號的話不清：清掉的字會被當成刪除，同步到雲端
        guard !didReset, !Cloud.shared.signedIn, UserDefaults.standard.bool(forKey: "resetDemo"),
              Bundle.main.bundleIdentifier?.hasSuffix(".demo") == true else { return }
        didReset = true
        try? ctx.delete(model: ReviewLog.self)
        try? ctx.delete(model: WordList.self)
        try? ctx.delete(model: Word.self)
        try? ctx.save()
    }

    struct Round {
        let prompt: String, zh: String, pos: String, toZh: Bool
        let options: [String], answer: Int
        /// the computer's pick and how long it takes
        let bot: Int, botMs: Double
    }

    static let demoRounds: [Round] = [
        .init(prompt: "persuade", zh: "說服", pos: "v.", toZh: true, options: ["猶豫", "說服", "承認", "避免"], answer: 1, bot: 1, botMs: 3600),
        .init(prompt: "scarce", zh: "稀少的", pos: "adj.", toZh: true, options: ["稀少的", "明顯的", "謹慎的", "巨大的"], answer: 0, bot: 2, botMs: 2800),
        .init(prompt: "放棄", zh: "abandon", pos: "v.", toZh: false, options: ["absorb", "admire", "abandon", "arrange"], answer: 2, bot: 2, botMs: 4200),
        .init(prompt: "vivid", zh: "生動的", pos: "adj.", toZh: true, options: ["模糊的", "古老的", "安靜的", "生動的"], answer: 3, bot: 3, botMs: 3100),
        .init(prompt: "reluctant", zh: "不情願的", pos: "adj.", toZh: true, options: ["熱心的", "不情願的", "可靠的", "多餘的"], answer: 1, bot: 0, botMs: 3900),
        .init(prompt: "增加", zh: "increase", pos: "v.", toZh: false, options: ["increase", "include", "insist", "inform"], answer: 0, bot: 0, botMs: 3300),
        .init(prompt: "hesitate", zh: "猶豫", pos: "v.", toZh: true, options: ["慶祝", "抱怨", "猶豫", "允許"], answer: 2, bot: 2, botMs: 2500),
        .init(prompt: "fragile", zh: "易碎的", pos: "adj.", toZh: true, options: ["易碎的", "流利的", "新鮮的", "常見的"], answer: 0, bot: 3, botMs: 4500),
        .init(prompt: "保護", zh: "protect", pos: "v.", toZh: false, options: ["provide", "protest", "produce", "protect"], answer: 3, bot: 3, botMs: 3800),
        .init(prompt: "generous", zh: "慷慨的", pos: "adj.", toZh: true, options: ["天才的", "慷慨的", "溫和的", "一般的"], answer: 1, bot: 1, botMs: 2900),
    ]

    /// 錄影用名字（只在 Debug）：`JUANGO_ME_NAME`／`JUANGO_BOT_NAME` 換掉自己與電腦對手的顯示名稱
    private static func envName(_ key: String, _ fallback: String) -> String {
        #if DEBUG
        if let v = ProcessInfo.processInfo.environment[key], !v.isEmpty { return v }
        #endif
        return fallback
    }
    static let botName = envName("JUANGO_BOT_NAME", "電腦")

    static let demoMe = BattlePlayer(name: envName("JUANGO_ME_NAME", "HowWeiChi"), rating: 1218, tier: 3, games: 12, wins: 7, losses: 4, draws: 1,
                                 pid: "demo-me", tierName: "至尊星耀", tierFrom: 1200, tierNext: 1400, nextName: "無雙卷哥",
                                 season: BattleSeasonLabel.current(), open: true)

    /// 離線的自己：不是登入帳號，沒有段位
    static var me: BattlePlayer {
        offline ? BattlePlayer(name: "你", rating: 1000, tier: 1, games: 0, wins: 0, losses: 0, draws: 0, pid: "offline-me",
                               tierName: "離線練習", tierFrom: 0, tierNext: 0, nextName: "", season: "", open: false) : demoMe
    }
    /// 這場用的題目：離線是從字典隨機抽（電腦約七成答對），錄影用的固定組只在 -localBot
    nonisolated(unsafe) static var current: [Round] = demoRounds
    static var rounds: [Round] { current }
    static func makeRounds(count: Int = 10) -> [Round] {
        guard offline else { return demoRounds }
        func first(_ zh: [String]) -> String { zh.first ?? "" }
        let pool = Dictionary_.all.filter { !$0.zh.isEmpty && !$0.w.contains(" ") && first($0.zh).count <= 8 }
        guard pool.count > 20 else { return demoRounds }
        return (0..<count).map { _ in
            let e = pool.randomElement()!
            let toZh = Bool.random()
            let same = pool.filter { $0.w != e.w && $0.pos == e.pos }
            let others = Array((same.count >= 3 ? same : pool.filter { $0.w != e.w }).shuffled().prefix(3))
            let answerText = toZh ? first(e.zh) : e.w
            var options = others.map { toZh ? first($0.zh) : $0.w } + [answerText]
            options.shuffle()
            let answer = options.firstIndex(of: answerText) ?? 0
            let bot = Double.random(in: 0..<1) < 0.7 ? answer : (0..<4).filter { $0 != answer }.randomElement()!
            return Round(prompt: toZh ? e.w : first(e.zh), zh: toZh ? first(e.zh) : e.w, pos: e.pos, toZh: toZh,
                         options: options, answer: answer, bot: bot, botMs: Double.random(in: 2200...6500))
        }
    }

    static var nowMs: Double { Date.now.timeIntervalSince1970 * 1000 }

    static func side(bot: Bool, score: Int = 0) -> BattleState.Side {
        bot ? .init(name: botName, rating: 1236, tier: 3, score: score, pid: "demo-bot", tierName: "至尊星耀")
            : .init(name: me.name, rating: me.rating, tier: me.tier, score: score, pid: me.pid, tierName: me.tierName)
    }

    static func waiting(withBot: Bool) -> BattleState {
        .init(id: matchID, status: "waiting", rated: false, code: code, round: 0, now: nowMs,
              you: side(bot: false), opponent: withBot ? side(bot: true) : nil)
    }

    /// 33 for a right answer plus up to 67 for speed, close to the server's curve
    static func points(_ ms: Double) -> Int { BattleBalance.points(ms: ms, correct: true) }

    /// Plays the whole match, handing every new state to `apply`. `pick` is the player's answer to a round so far.
    @MainActor
    static func play(pick: (Int) -> (option: Int, ms: Double)?, apply: (BattleState) -> Void) async throws {
        current = makeRounds()
        var you = side(bot: false), bot = side(bot: true)
        var last: BattleState.Last?
        for (i, r) in rounds.enumerated() {
            let n = i + 1
            // the countdown before the first question; later, how long the last answer stays on screen
            let starts = nowMs + (n == 1 ? 3500 : 2600)
            var s = BattleState(id: matchID, status: "playing", rated: false, code: nil, round: n, now: nowMs,
                                you: you, opponent: bot, starts: starts, ends: starts + roundMs,
                                answered: false, opponentAnswered: false, last: last, rounds: rounds.count, roundMs: Int(roundMs))
            apply(s)
            try await Task.sleep(for: .milliseconds(Int(max(0, starts - nowMs - 900))))
            s.question = .init(n: n, toZh: r.toZh, prompt: r.prompt, options: r.options, pos: r.pos)
            s.now = nowMs
            apply(s)
            while pick(n) == nil || nowMs < starts + r.botMs {
                if nowMs >= starts + roundMs { break }
                if s.opponentAnswered == false, nowMs >= starts + r.botMs { s.opponentAnswered = true; s.now = nowMs; apply(s) }
                try await Task.sleep(for: .milliseconds(80))
            }
            // both answers in: a short beat before they are revealed
            try await Task.sleep(for: .milliseconds(350))
            let mine = pick(n)
            let got = mine.map { $0.option == r.answer ? points($0.ms) : 0 } ?? 0
            let theirs = r.bot == r.answer ? points(r.botMs) : 0
            you.score += got
            bot.score += theirs
            let term = r.toZh ? r.prompt : r.zh, zh = r.toZh ? r.zh : r.prompt
            last = .init(n: n, answer: r.answer, term: term, zh: zh, pick: mine?.option, points: got,
                         opponentPick: r.bot, opponentPoints: theirs)
            if n < rounds.count { continue }
            let words = rounds.enumerated().map { j, w in
                BattleState.Word(term: w.toZh ? w.prompt : w.zh, zh: w.toZh ? w.zh : w.prompt, right: pick(j + 1)?.option == w.answer)
            }
            s.status = "finished"; s.question = nil; s.now = nowMs; s.you = you; s.opponent = bot; s.last = last
            s.result = .init(outcome: you.score > bot.score ? "win" : you.score < bot.score ? "loss" : "draw",
                             reason: "score", delta: 0, words: words)
            apply(s)
        }
    }
}
