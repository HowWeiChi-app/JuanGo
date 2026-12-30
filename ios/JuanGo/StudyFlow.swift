import SwiftUI
import SwiftData

// MARK: - Flow (setup → session → streak → summary)

struct StudyFlow: View {
    let request: StudyRequest
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    enum Phase { case setup, running, streak, summary }
    @State private var phase = Phase.setup
    @State private var engine: SessionEngine?
    @State private var studiedBefore = false
    @State private var lastRound = 0
    @State private var lastResults: [RoundResult] = []
    /// The request's words shuffled once: the setup's random draw, the card order and the example prefetch all use it.
    @State private var order: StudyRequest

    init(request: StudyRequest) {
        self.request = request
        _order = State(initialValue: StudyRequest(title: request.title, words: request.words.shuffled()))
    }

    var body: some View {
        ZStack {
            settings.theme.background.ignoresSafeArea()
            PaperGrainView().ignoresSafeArea()   // 和其他頁一樣的紙紋
            Group {
            switch phase {
            case .setup:
                SessionSetupView(request: order, onClose: { dismiss() }) { words, types, listening, endless in
                    studiedBefore = Stats(logs: fetchLogs(), words: []).studiedToday > 0
                    engine = SessionEngine(words: words, types: types, listening: listening, endless: endless)
                    phase = .running
                }
            case .running:
                if let engine {
                    SessionView(engine: engine, title: request.title, onClose: { finish(engine) })
                        .onChange(of: engine.current == nil) { _, ended in if ended { finish(engine) } }
                }
            case .streak:
                StreakView(stats: endStats ?? currentStats()) { phase = .summary }
                    .readableColumn().hingeCentered()
            case .summary:
                SummaryView(stats: endStats ?? currentStats(), roundCount: lastRound, results: lastResults,
                            onAgain: {
                                let words = request.words.filter(\.isLive)
                                guard !words.isEmpty else { dismiss(); return }   // 這一輪的字都刪光了
                                order = StudyRequest(title: request.title, words: words.shuffled()); phase = .setup
                            }, onDone: { dismiss() },
                            onRetry: { order = StudyRequest(title: "答錯的字", words: $0.filter(\.isLive).shuffled()); phase = .setup })
                    .readableColumn().hingeCentered()
            }
            }
        }
        .animation(.easeInOut, value: phase)
        // background example sentences wait until the round closes, so the screens behind it don't redraw
        .onAppear {
            ExampleStore.shared.holdBackground = true
        }
        .onDisappear { ExampleStore.shared.holdBackground = false }

        #if DEBUG
        .task {
            guard let m = ProcessInfo.processInfo.environment["JUANGO_STUDY"] else { return }
            if m.hasPrefix("q:") {
                // JUANGO_FIRST=<term> puts that word first, to look at one word's question
                var words = request.words
                if let f = ProcessInfo.processInfo.environment["JUANGO_FIRST"], let w = Library.word(f, in: ctx) {
                    words = [w] + words.filter { $0.term != w.term }
                }
                engine = SessionEngine(words: words, types: QType(rawValue: String(m.dropFirst(2))).map { [$0] }, listening: false)
                phase = .running
            } else if m == "summary" {
                // a few of the round's words with mixed grades, to look at the results list
                lastResults = zip(request.words.prefix(4), [Grade.good, .again, .unsure, .good]).map { RoundResult(word: $0, grade: $1) }
                lastRound = lastResults.count; phase = .summary
            }
            else if m == "streak" { phase = .streak }
        }
        #endif
    }

    /// Fetched when a round ends instead of kept live with @Query: a live query re-fetched every word and log
    /// on each answer (and each example sentence saved) and re-rendered the whole round.
    @State private var endStats: Stats?
    private func fetchLogs() -> [ReviewLog] { (try? ctx.fetch(FetchDescriptor<ReviewLog>())) ?? [] }
    private func currentStats() -> Stats { Stats(logs: fetchLogs(), words: (try? ctx.fetch(FetchDescriptor<Word>())) ?? []) }

    private func finish(_ engine: SessionEngine) {
        endStats = currentStats()
        lastRound = engine.done.count
        lastResults = engine.results
        guard lastRound > 0 else { dismiss(); return }
        phase = studiedBefore ? .summary : .streak
    }
}

struct SessionSetupView: View {
    let request: StudyRequest
    var onClose: () -> Void
    var onStart: ([Word], [QType]?, Bool, Bool) -> Void
    @AppStorage("ownBar") private var ownBar = true
    @State private var smart = !UserDefaults.standard.bool(forKey: "practiceManual")
    @State private var types = Set((UserDefaults.standard.stringArray(forKey: "practiceTypes") ?? [QType.flashcard.rawValue]).compactMap(QType.init))
    @State private var listening = UserDefaults.standard.bool(forKey: "practiceListening")
    /// 題數: 0 = all words, -1 = 無盡模式, otherwise draw this many (words due for review first).
    @State private var limit = 0
    /// The count picked last time, so a big list doesn't default to an 80-minute round every time.
    @AppStorage("practiceLimit") private var savedLimit = 20
    /// The random draw for the current count, kept so the preview and the round use the same words.
    @State private var drawn: [Word] = []

    private var endless: Bool { limit == -1 }
    private var words: [Word] { limit > 0 ? drawn : request.words }
    private var drawOptions: [Int] { [5, 10, 20, 30, 50].filter { $0 < request.words.count } }

    var body: some View {
        NavigationStack {
            page
                .columnTitle("本輪設定", subtitle: request.title)
                .readableColumn().hingeCentered()
                .ownLeadingButton(icon: "xmark", label: "關閉", action: onClose)
                .toolbar { if !ownBar { ToolbarItem(placement: .cancellationAction) { Button(role: .close, action: onClose) } } }
                .containerBackground(.clear, for: .navigation)
        }
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: 16) {
            OutlinedSegmentedPicker(selection: $smart, options: [(true, "自動安排"), (false, "手動挑選")])
            ScrollView {
                if smart { smartPanel } else { typeSection }
            }
            .scrollIndicators(.hidden)
            VStack(spacing: 10) {
                AppPopMenu {
                    AppChoices(selection: Binding(get: { limit }, set: { limit = $0; savedLimit = $0 }),
                               options: [("全部 \(request.words.count) 個", 0)] + drawOptions.map { ("\($0) 個", $0) } + [("無盡模式", -1)])
                } label: {
                    HStack(spacing: 10) {
                        LIcon(endless ? "infinity" : "list.number", size: 20, play: endless).fontWeight(.semibold).foregroundStyle(Color.themeAccent)
                        Text("題數").foregroundStyle(.textSecondary)
                        Spacer()
                        Text(drawLabel).fontWeight(.bold)
                        LIcon("chevron.up.chevron.down").font(.app(.caption)).foregroundStyle(.textSecondary)
                    }
                    .font(.app(.subheadline)).foregroundStyle(.primary)
                    .card(padding: 14)
                }
                .buttonStyle(.pressCard)
                Button { start() } label: {
                    Label("開始練習", pulso: "play.fill")
                }
                .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, height: 54, glass: true))
                .disabled(request.words.isEmpty || (!smart && types.isEmpty))
            }
        }
        .padding(.horizontal, 18)
        .onAppear {
            // last time's count, if this list is big enough for it; otherwise the closest smaller one
            if savedLimit == -1 { limit = -1 }
            else if savedLimit > 0 { limit = drawOptions.last { $0 <= savedLimit } ?? 0 }
        }
        // start writing example sentences while the round is being set up, so the first cards already have them —
        // in the order the round will actually ask them (due words first), and only once the cover has finished
        // sliding up: prepare() saves cached sentences into the words, which mid-animation made the cover stutter
        .task(id: limit) {
            try? await Task.sleep(for: .milliseconds(500))
            ExampleStore.shared.prepare(Array(words.prefix(6)))
        }
        .onChange(of: limit, initial: true) { _, n in
            // the words are already shuffled; keep that order within each group
            let w = request.words
            let ordered = w.filter(\.isDue) + w.filter { !$0.isDue && !$0.isMastered } + w.filter { !$0.isDue && $0.isMastered }
            drawn = n > 0 ? Array(ordered.prefix(n)) : []
        }
        #if DEBUG
        .task {   // device testing: JUANGO_AUTOSTART=1 presses 開始練習 after a moment, like a tap
            guard ProcessInfo.processInfo.environment["JUANGO_AUTOSTART"] != nil else { return }
            try? await Task.sleep(for: .seconds(2))
            start()
        }
        #endif
    }

    /// 記住這次的練習方式，下次打開就是一樣的（只記在這支手機）
    private func start() {
        let d = UserDefaults.standard
        d.set(!smart, forKey: "practiceManual")
        d.set(listening, forKey: "practiceListening")
        d.set(types.map(\.rawValue), forKey: "practiceTypes")
        onStart(endless ? request.words : words, smart ? nil : Array(types), listening, endless)
    }

    private var drawLabel: String {
        switch limit {
        case 0: "全部 \(request.words.count) 個"
        case -1: "無盡模式"
        default: "\(limit) 個"
        }
    }

    /// The setup card while 無盡模式 is picked.
    private var endlessCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                LIcon("infinity", size: 34, play: true).fontWeight(.semibold).foregroundStyle(Color.themeAccent)
                Text("無盡模式").font(.app(size: 34, .semibold))
            }
            Text("從 \(request.words.count) 個單字中隨機抽考，一輪結束後重新抽選，可隨時按左上角結束。")
                .font(.app(.subheadline)).foregroundStyle(.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var smartPanel: some View {
        let review = words.filter { !$0.isNew }.count
        let fresh = words.count - review
        let breakdown = Swift.Dictionary(grouping: words) { QType.fitted(QType.smart(for: $0, listening: false), for: $0) }
        return VStack(spacing: 12) {
            if endless { endlessCard } else {
            VStack(alignment: .leading, spacing: 6) {
                Text("\(words.count) 個字").font(.app(size: 34, .semibold))
                Text("複習 \(review)・新字 \(fresh)・約 \(max(1, words.count / 2)) 分鐘").foregroundStyle(.textSecondary)
                Divider().padding(.vertical, 6)
                ForEach(QType.allCases.filter { breakdown[$0] != nil }) { t in
                    let n = breakdown[t]!.count
                    HStack {
                        Text(t.rawValue).font(.app(.subheadline, .bold)).lineLimit(1).fixedSize().frame(minWidth: 64, alignment: .leading)
                        GeometryReader { g in
                            Capsule().fill(Color.themeAccent).frame(width: g.size.width * CGFloat(n) / CGFloat(max(1, words.count)))
                        }.frame(height: 6)
                        Text("\(n)").font(.app(.subheadline, .bold))
                    }
                }
            }.card()
            }
            Toggle(isOn: $listening) { Label { Text("包含聽力題") } icon: { LIcon("headphones").foregroundStyle(Color.themeAccent) }.font(.app(.headline)) }.card()
            Text("自動安排會依熟練階梯出題：初見單字以翻卡片練習，熟練度越高則改考中翻英、克漏字與拼字。僅練習部分單字時，優先安排待複習者。")
                .font(.app(.caption)).foregroundStyle(.textSecondary)
        }
    }

    private func heading(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.app(.title3, .bold))
            Text(subtitle).font(.app(.footnote)).foregroundStyle(.textSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// The question types, gathered into four kinds; any number of them can be on.
    private static let kinds: [(name: String, icon: String, types: [QType])] = [
        ("翻卡片", "rectangle.on.rectangle.angled", [.flashcard]),
        ("基礎", "eye", [.enToZh, .zhToEn]),
        ("精實", "pencil.line", [.cloze, .spelling]),
        ("聽力", "headphones", [.listenZh, .listenEn, .listenSpell]),
    ]

    private var typeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            if endless { endlessCard }
            heading("題目類型", "選擇要練習的題型（可複選）")
            HStack(spacing: 8) {
                ForEach(Self.kinds, id: \.name) { kind in
                    let on = !types.isDisjoint(with: kind.types)
                    let all = types.isSuperset(of: kind.types)
                    Button {
                        // 全選這一區；已經全選才是全部取消
                        if all { types.subtract(kind.types) } else { types.formUnion(kind.types) }
                    } label: {
                        VStack(spacing: 10) {
                            LIcon(kind.icon, size: 30).foregroundStyle(Color.themeAccent)
                            Text(kind.name).font(.app(.subheadline, .bold)).lineLimit(1).minimumScaleFactor(0.7)
                            LIcon(all ? "checkmark.circle.fill" : on ? "minus.circle.fill" : "circle", size: 24)
                                .foregroundStyle(on ? Color.themeAccent : Color.secondary.opacity(0.5))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14).padding(.horizontal, 4)
                        .outlinedHardShadow(border: on ? Color.themeAccent : nil, lineWidth: on ? 2.5 : 1.5)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.pressCard)
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityValue(on && !all ? "部分選取" : "")
                }
            }
            // 一開始就列出所有題型，可以單獨開關；上面的方塊一次選整區
            ForEach(Self.kinds.filter { $0.types.count > 1 }, id: \.name) { kind in
                detail(kind.name, kind.types)
            }
        }
    }

    private func detail(_ name: String, _ modes: [QType]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name).font(.app(.footnote, .bold)).foregroundStyle(.textSecondary).accessibilityAddTraits(.isHeader)
            ForEach(modes) { t in
                let on = types.contains(t)
                if t != modes.first { Divider() }
                Button { if on { types.remove(t) } else { types.insert(t) } } label: {
                    HStack {
                        Text(t.rawValue).font(.app(.headline))
                        Spacer()
                        LIcon(on ? "checkmark.circle.fill" : "circle", size: 22)
                            .foregroundStyle(on ? Color.themeAccent : Color.secondary.opacity(0.5))
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .card(padding: 14)
    }
}
