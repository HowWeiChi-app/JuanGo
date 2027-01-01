import SwiftUI
import SwiftData

// MARK: - Past papers (考古題)

/// 收錄的三種考試；出處和授權在 tools/exams/來源.json
nonisolated enum ExamKind: String, CaseIterable {
    case gsat, tve, cap
    var name: String { switch self { case .gsat: "學測"; case .tve: "統測"; case .cap: "會考" } }
    var org: String { switch self { case .gsat: "大考中心"; case .tve: "技專校院入學測驗中心"; case .cap: "臺師大心測中心" } }
}

/// One paper's English multiple-choice part, from exams.json (tools/exams/解析歷屆.py): the official papers and
/// their answers. Questions that need a picture, the 混合題 and the written part are left out.
nonisolated struct Exam: Decodable, Identifiable, Hashable {
    /// 沒有寫的是學測：1.1.0 以前只有學測，那時的分數、進度和線上修正檔都只記年份
    let exam: String?
    let year: Int
    let title: String
    let groups: [ExamGroup]
    /// 線上修正過幾次（tools/content/發布修正.py）
    var rev: Int?
    var kind: ExamKind { exam.flatMap(ExamKind.init) ?? .gsat }
    var id: String { kind == .gsat ? "\(year)" : "\(kind.rawValue)-\(year)" }
    /// 這份考卷有的題型，照出現的順序
    var sections: [String] { groups.map(\.section).reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }
    var questionCount: Int { groups.reduce(0) { $0 + $1.questions.count } }
}

nonisolated struct ExamGroup: Decodable, Hashable {
    let section: String
    let kind: String          // vocab, dialog, cloze, fill, structure, reading
    /// paragraphs split by a blank line; a numbered blank is written ⟨n⟩, underlined words ‹like this›
    let passage: String?
    /// 文意選填 and 篇章結構: one set of options for every blank in the group
    let shared: [String]?
    let questions: [ExamQuestion]
}

nonisolated struct ExamQuestion: Decodable, Hashable {
    let n: Int
    let stem: String
    let options: [String]
    let answer: Int
}

@MainActor enum ExamStore {
    nonisolated static let all: [Exam] = {
        guard let url = Bundle.main.url(forResource: "exams", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([Exam].self, from: data) else { return [] }
        return ContentPatch.downloaded?.apply(to: list) ?? list
    }()

    /// 學測 only: the years a word was an option in a 詞彙, 綜合測驗 or 文意選填 question (the words the papers test).
    static let years: [String: [Int]] = {
        var m: [String: Set<Int>] = [:]
        for e in all where e.kind == .gsat {
            for g in e.groups where ["vocab", "cloze", "fill"].contains(g.kind) {
                let options = (g.shared ?? []) + g.questions.flatMap(\.options)
                for o in options where !o.contains(" ") {
                    if let d = Dictionary_.lookup(o) { m[d.w.lowercased(), default: []].insert(e.year) }
                }
            }
        }
        return m.mapValues { $0.sorted(by: >) }
    }()
    static func years(for term: String) -> [Int] { years[term.lowercased()] ?? [] }

    // last score per paper and section, "答對/題數"
    private static let key = "examScores"
    static func score(_ exam: Exam, _ section: String) -> String? {
        (UserDefaults.standard.dictionary(forKey: key) as? [String: String])?["\(exam.id)-\(section)"]
    }
    static func save(_ exam: Exam, _ section: String, right: Int, of total: Int) {
        var d = (UserDefaults.standard.dictionary(forKey: key) as? [String: String]) ?? [:]
        d["\(exam.id)-\(section)"] = "\(right)/\(total)"
        UserDefaults.standard.set(d, forKey: key)
    }

    // an unfinished run per paper and section: [current index, then question number, pick, …]
    private static let progressKey = "examProgress"
    static func progress(_ exam: Exam, _ section: String) -> (index: Int, picks: [Int: Int])? {
        guard let a = (UserDefaults.standard.dictionary(forKey: progressKey) as? [String: [Int]])?["\(exam.id)-\(section)"],
              a.count % 2 == 1 else { return nil }
        let picks = stride(from: 1, to: a.count, by: 2).map { (a[$0], a[$0 + 1]) }
        return (a[0], Dictionary(picks) { _, last in last })
    }
    static func keep(_ exam: Exam, _ section: String, _ progress: (index: Int, picks: [Int: Int])?) {
        var d = (UserDefaults.standard.dictionary(forKey: progressKey) as? [String: [Int]]) ?? [:]
        d["\(exam.id)-\(section)"] = progress.map { p in [p.index] + p.picks.flatMap { [$0.key, $0.value] } }
        UserDefaults.standard.set(d, forKey: progressKey)
    }
}

/// "115 學測" tags for a word that the papers tested.
struct ExamYearsTag: View {
    let term: String
    /// 探索字卡上：和旁邊的級數、詞性一樣大
    var onCard = false
    var body: some View {
        let ys = ExamStore.years(for: term)
        if !ys.isEmpty {
            let text = "考過 " + ys.map(String.init).joined(separator: "・") + " 學測"
            if onCard { CardTag(text: text, color: .hsnuMagenta, fill: .hsnuMagentaFill) } else {
                Text(text)
                    .font(.app(.caption, .bold)).foregroundStyle(Color.hsnuMagenta)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: Radius.section, style: .continuous).fill(Color.hsnuMagentaFill))
            }
        }
    }
}

// MARK: - Exam screen

struct ExamView: View {
    let exam: Exam
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    @Environment(AppSettings.self) private var settings
    @AppStorage("ownBar") private var ownBar = true

    private struct Item: Hashable { let group: Int; let q: ExamQuestion }
    @State private var run: [Item] = []
    @State private var section = ""
    @State private var index = 0
    @State private var picks: [Int: Int] = [:]     // question number → option picked (-1: 不知道)
    @State private var finished = false
    @State private var lookup: LookupTerm?
    @State private var added = false
    @State private var panelOpen = true
    @State private var panelDrag: CGFloat = 0
    @State private var panelContent: CGFloat = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if run.isEmpty { menu } else if finished { results } else { question }
            }
            .columnTitle(exam.title, subtitle: run.isEmpty || finished ? "" : "\(section)・第 \(min(index + 1, run.count)) / \(run.count) 題")
            .readableColumn().hingeCentered()
            .ownLeadingButton(icon: (run.isEmpty || finished) ? "xmark" : "chevron.left",
                              label: (run.isEmpty || finished) ? "關閉" : "回到題型") {
                if run.isEmpty || finished { dismiss() } else { run = [] }
            }
            .toolbar {
                if !ownBar {
                    ToolbarItem(placement: .cancellationAction) {
                        if run.isEmpty || finished { Button(role: .close) { dismiss() } }
                        else { Button("回到題型", pulso: "chevron.left") { run = [] } }
                    }
                }
            }
            .containerBackground(.clear, for: .navigation)
        }
        .themedBackground(insetsScrollContent: false, scrolls: false)
        .sheet(item: $lookup) { WordConfirmSheet(term: $0.term) }
        .sensoryFeedback(trigger: picks.count) { _, _ in
            guard settings.haptics, let item = current, let p = picks[item.q.n] else { return nil }
            return p == item.q.answer ? .success : .error
        }
    }

    private var current: Item? { index < run.count ? run[index] : nil }

    // MARK: choosing a part

    private var menu: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Button { start(nil) } label: {
                        Label(ExamStore.progress(exam, "整份").map { "繼續整份作答・已答 \($0.picks.count) / \(exam.questionCount) 題" }
                              ?? "整份作答・\(exam.questionCount) 題", pulso: "doc.text.fill")
                    }
                    .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
                    Text("僅收錄\(exam.kind.org)公布試題的選擇題，需要看圖作答的題目未收錄。")
                        .font(.app(.footnote)).foregroundStyle(.textSecondary)
                        .padding(.horizontal, 14)
                }
                SectionBox(header: "依題型練習") {
                    VStack(spacing: 0) {
                        ForEach(Array(exam.sections.enumerated()), id: \.element) { i, s in
                            if i > 0 { Divider() }
                            let n = exam.groups.filter { $0.section == s }.reduce(0) { $0 + $1.questions.count }
                            Button { start(s) } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(s).foregroundStyle(.primary)
                                        Text("\(n) 題" + (ExamStore.progress(exam, s).map { "・作答中，已答 \($0.picks.count) 題" }
                                                           ?? ExamStore.score(exam, s).map { "・上次答對 \($0)" } ?? ""))
                                            .font(.app(.caption)).foregroundStyle(.textSecondary)
                                    }
                                    Spacer()
                                    LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                                }
                                .sectionRow().contentShape(Rectangle())
                            }
                            .buttonStyle(.press)
                        }
                    }
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .blursTopAfterScroll()
    }

    private func start(_ s: String?) {
        section = s ?? "整份"
        run = exam.groups.enumerated().filter { s == nil || $0.element.section == s }
            .flatMap { i, g in g.questions.map { Item(group: i, q: $0) } }
        let saved = ExamStore.progress(exam, section)
        index = min(saved?.index ?? 0, max(run.count - 1, 0)); picks = saved?.picks ?? [:]; finished = false; added = false
        // left right after a correct answer, before it moved on by itself
        if let item = current, picks[item.q.n] == item.q.answer { advance() }
    }

    // MARK: a question

    @ViewBuilder private var question: some View {
        if let item = current {
            let g = exam.groups[item.group]
            if let passage = g.passage {
                GeometryReader { geo in
                    let height = panelHeight(in: geo.size.height)
                    // 文章鋪滿整頁，題目在底部可上下拉的卡片裡：收起來專心讀，拉上來作答
                    passageView(passage, group: item.group, current: item.q.n, bottom: height)
                        .id(item.group)
                        .overlay(alignment: .bottom) { panel(item, g, height: height) }
                }
                // 閱讀測驗先讀文章再看題目；其他題型要對著空格選，直接打開
                .onChange(of: item.group, initial: true) { panelOpen = g.kind != "reading" || picks[item.q.n] != nil }
            } else {
                ScrollView { questionBody(item, g).padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24) }
                    .scrollIndicators(.hidden)
                    .blursTopAfterScroll()
                    .id(index)
            }
        }
    }

    private func questionBody(_ item: Item, _ g: ExamGroup) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 12) { prompt(item, g) }
                .modifier(StaggerIn(index: -1))
            options(item, g)
            next(item)
        }
    }

    // MARK: 題目卡片（底部，可上下拉）

    private static let panelHandle: CGFloat = 26
    private static let panelClosed: CGFloat = 112

    private func panelHeight(in page: CGFloat) -> CGFloat {
        let open = min(Self.panelHandle + panelContent, page * 0.68)
        let base = panelOpen ? max(open, Self.panelClosed) : Self.panelClosed
        return min(max(base - panelDrag, Self.panelClosed), page * 0.86)
    }

    private func panel(_ item: Item, _ g: ExamGroup, height: CGFloat) -> some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: Radius.section, topTrailingRadius: Radius.section, style: .continuous)
        return VStack(spacing: 0) {
            Capsule().fill(Color.secondary.opacity(0.45)).frame(width: 40, height: 5)
                .frame(maxWidth: .infinity).frame(height: Self.panelHandle)
                .contentShape(Rectangle())
                .onTapGesture { withAnimation(.snappy) { panelOpen.toggle() } }
                .gesture(panelGesture)
                .accessibilityElement()
                .accessibilityLabel(panelOpen ? "收起題目" : "展開題目")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { withAnimation(.snappy) { panelOpen.toggle() } }
            ScrollView {
                questionBody(item, g)
                    .padding(.horizontal, 20).padding(.bottom, 16)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height.rounded() } action: { panelContent = $0 }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDisabled(!panelOpen)
            .id(index)
            // 收起來時整張都是拉柄：點一下就展開，不會誤選到露出來的選項
            .overlay {
                if !panelOpen {
                    Color.clear.contentShape(Rectangle())
                        .onTapGesture { withAnimation(.snappy) { panelOpen = true } }
                        .gesture(panelGesture)
                        .accessibilityHidden(true)
                }
            }
        }
        .frame(height: height, alignment: .top)
        .clipped()
        .background {
            ZStack {
                shape.fill(settings.theme.background)
                PaperGrainView().clipShape(shape)
                shape.stroke(Color.inkOutline, lineWidth: 1.5)
            }
            .padding(.horizontal, -1.5)
            .ignoresSafeArea(edges: .bottom)
        }
        .animation(.snappy, value: panelContent)
    }

    private var panelGesture: some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .onChanged { panelDrag = $0.translation.height }
            .onEnded { v in
                withAnimation(.snappy) {
                    if v.predictedEndTranslation.height < -40 { panelOpen = true }
                    else if v.predictedEndTranslation.height > 40 { panelOpen = false }
                    panelDrag = 0
                }
            }
    }

    private func passageView(_ passage: String, group: Int, current: Int, bottom: CGFloat) -> some View {
        let paras = passage.components(separatedBy: "\n\n")
        var filled: [Int: (String, Bool)] = [:]
        let g = exam.groups[group]
        for q in g.questions {
            if let p = picks[q.n] {
                let opts = g.shared ?? q.options
                filled[q.n] = (opts.indices.contains(q.answer) ? opts[q.answer] : "", p == q.answer)
            }
        }
        let here = paras.firstIndex { $0.contains("⟨\(current)⟩") }
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(paras.enumerated()), id: \.offset) { i, p in
                        PassageText(text: p, current: g.kind == "reading" ? nil : current, filled: filled) { lookup = LookupTerm(term: $0) }
                            .id(i)
                    }
                }
                .padding(.horizontal, 22).padding(.top, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .blursTopAfterScroll()
            .contentMargins(.bottom, bottom + 16, for: .scrollContent)   // 最後一行能捲到題目卡片上面
            .onAppear { if let here { proxy.scrollTo(here, anchor: .top) } }
            .onChange(of: current) { if let here { withAnimation { proxy.scrollTo(here, anchor: .top) } } }
        }
    }

    @ViewBuilder private func prompt(_ item: Item, _ g: ExamGroup) -> some View {
        Text("第 \(item.q.n) 題・\(g.section)").font(.app(.caption, .bold)).foregroundStyle(Color.hsnuNavy)
        switch g.kind {
        case "cloze", "fill", "structure":
            Text("選出最適合填入空格 (\(item.q.n)) 的選項").font(.app(.headline))
        default:
            PassageText(text: item.q.stem, current: nil, filled: [:], font: .app(.title3, .semibold)) { lookup = LookupTerm(term: $0) }
        }
    }

    @ViewBuilder private func options(_ item: Item, _ g: ExamGroup) -> some View {
        let opts = g.shared ?? item.q.options
        let picked = picks[item.q.n]
        // an option shared by the whole group (文意選填, 篇章結構) that already filled another blank is dimmed,
        // as on paper it is used once; elsewhere each question has its own options, so nothing is
        let used = g.shared == nil ? [] : Set(g.questions.filter { $0.n != item.q.n && picks[$0.n] != nil }.map(\.answer))
        let rows = ForEach(Array(opts.enumerated()), id: \.offset) { i, o in
            AnswerOption(letter: String(UnicodeScalar(65 + i)!), text: o,
                         state: picked == nil ? (used.contains(i) ? .used : .idle) : i == item.q.answer ? .right : picked == i ? .wrong : .idle) {
                choose(i, item)
            }
            .allowsHitTesting(picked == nil)
            .modifier(StaggerIn(index: i, key: item.q.n))
        }
        if g.kind == "fill" {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) { rows }
        } else {
            VStack(spacing: 10) { rows }
        }
        if picked == nil {
            Button("不知道") { choose(-1, item) }
                .buttonStyle(.press)
                .font(.app(.subheadline, .semibold)).foregroundStyle(Color.themeAccent)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
    }

    @ViewBuilder private func next(_ item: Item) -> some View {
        if let p = picks[item.q.n], p != item.q.answer {
            Button(index + 1 < run.count ? "下一題" : "看結果") { advance() }
                .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
                .padding(.top, 6)
        }
    }

    private func choose(_ i: Int, _ item: Item) {
        guard picks[item.q.n] == nil else { return }
        withAnimation(.snappy(duration: 0.2)) { picks[item.q.n] = i }
        ExamStore.keep(exam, section, (index, picks))
        if i == item.q.answer {
            // a right answer moves on by itself; a wrong one waits so the right option can be read
            let at = index
            Task { try? await Task.sleep(for: .seconds(0.8)); if index == at, !run.isEmpty, !finished, current == item { advance() } }
        }
    }

    private func advance() {
        if index + 1 < run.count {
            withAnimation(.snappy) { index += 1 }
            ExamStore.keep(exam, section, (index, picks))
        } else { finish() }
    }

    private func finish() {
        let right = run.count { picks[$0.q.n] == $0.q.answer }
        ExamStore.save(exam, section, right: right, of: run.count)
        for s in exam.sections {
            let part = run.filter { exam.groups[$0.group].section == s }
            if section == "整份", !part.isEmpty {
                ExamStore.save(exam, s, right: part.count { picks[$0.q.n] == $0.q.answer }, of: part.count)
            }
        }
        ExamStore.keep(exam, section, nil)
        finished = true
    }

    // MARK: results

    /// The right answers of missed 詞彙 / 綜合 / 文意 questions that are dictionary words.
    private var missedWords: [DictEntry] {
        var seen = Set<String>()
        return run.compactMap { item -> DictEntry? in
            let g = exam.groups[item.group]
            guard ["vocab", "cloze", "fill"].contains(g.kind), picks[item.q.n] != item.q.answer else { return nil }
            let opts = g.shared ?? item.q.options
            guard opts.indices.contains(item.q.answer), let e = Dictionary_.lookup(opts[item.q.answer]),
                  seen.insert(e.w).inserted else { return nil }
            return e
        }
    }

    private var results: some View {
        let right = run.count { picks[$0.q.n] == $0.q.answer }
        let missed = missedWords
        return ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 4) {
                    Text(section == "整份" ? "整份作答" : section).font(.app(.headline)).foregroundStyle(.textSecondary)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(right)").font(.app(size: 64, .semibold)).foregroundStyle(Color.hsnuNavy)
                        Text("/ \(run.count) 題").font(.app(.title3, .semibold)).foregroundStyle(.textSecondary)
                    }
                }
                .padding(.top, 20)
                HStack(spacing: 3) {
                    ForEach(run, id: \.self) { item in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(picks[item.q.n] == item.q.answer ? Color.hsnuSky : Color.hsnuMagenta)
                            .frame(maxWidth: .infinity).frame(height: 14)
                    }
                }
                .accessibilityHidden(true)
                VStack(spacing: 0) {
                    ForEach(exam.sections, id: \.self) { s in
                        let part = run.filter { exam.groups[$0.group].section == s }
                        if !part.isEmpty {
                            HStack {
                                Text(s)
                                Spacer()
                                Text("\(part.count { picks[$0.q.n] == $0.q.answer }) / \(part.count)").monospacedDigit().foregroundStyle(.textSecondary)
                            }
                            .font(.app(.body)).padding(.vertical, 10)
                            Divider()
                        }
                    }
                }
                if !missed.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("答錯的單字").font(.app(.subheadline, .bold))
                        FlowLayout(spacing: 8, lineSpacing: 8) {
                            ForEach(missed) { e in
                                Button { lookup = LookupTerm(term: e.w) } label: {
                                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                                        Text(e.w).font(.app(.subheadline, .semibold)).foregroundStyle(.primary)
                                        Text(e.zh.first ?? "").font(.app(.caption)).foregroundStyle(.textSecondary)
                                    }
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(Capsule().fill(Color.hsnuMagentaFill))
                                }
                                .buttonStyle(.press)
                            }
                        }
                        Button(added ? "已加入我的單字" : "全部加入我的單字") {
                            for e in missed { Library.add(e, fromExam: true, in: ctx) }
                            try? ctx.save(); added = true
                        }
                        .buttonStyle(PillButtonStyle())
                        .disabled(added)
                        .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack(spacing: 10) {
                    Button("其他題型") { run = [] }.buttonStyle(PillButtonStyle())
                    Button("完成") { dismiss() }.buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 30)
        }
        .blursTopAfterScroll()
    }
}

/// An answer-card option: the letter in a box that fills like a pencil mark, 天藍 when right, 紫紅 when wrong.
struct AnswerOption: View {
    enum State { case idle, used, right, wrong }
    let letter: String
    let text: String
    let state: State
    var action: () -> Void

    var body: some View {
        let marked = state == .right || state == .wrong
        Button(action: action) {
            HStack(spacing: 12) {
                Text(letter).font(.app(.subheadline, .bold)).monospaced()
                    .foregroundStyle(marked ? Color.white : Color.hsnuNavy)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(state == .right ? Color.hsnuSky : state == .wrong ? Color.hsnuMagenta : .clear))
                    .overlay(Circle().strokeBorder(Color.hsnuNavy.opacity(marked ? 0 : 0.5), lineWidth: 1.5))
                Text(text).font(.app(.headline)).multilineTextAlignment(.leading)
                    .foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                if state == .right { LIcon("checkmark").font(.app(.headline)).foregroundStyle(Color.hsnuSky).accessibilityLabel("正確答案") }
                else if state == .wrong { LIcon("xmark").font(.app(.headline)).foregroundStyle(Color.hsnuMagenta).accessibilityLabel("答錯") }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 54)
        }
        .buttonStyle(OutlinedCardButtonStyle(
            fill: state == .right ? Color.hsnuSkyFill : state == .wrong ? Color.hsnuMagentaFill : Color.cardFill,
            corner: Radius.section
        ))
        .opacity(state == .used ? 0.45 : 1)
    }
}

/// A paragraph of a paper: every word can be tapped to look it up, and ⟨n⟩ is drawn as the numbered
/// blank, highlighted while it is the question, and filled with the answer once answered. ‹words› are underlined.
struct PassageText: View {
    let text: String
    let current: Int?
    let filled: [Int: (String, Bool)]
    var font: Font = .app(.body)
    var onTap: (String) -> Void

    var body: some View {
        Text(attributed)
            .font(font)
            .lineSpacing(5)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.openURL, OpenURLAction { url in
                if url.host() == "w", let w = url.lastPathComponent.removingPercentEncoding { onTap(w) }
                return .handled
            })
            .accessibilityLabel(text.replacing(/[‹›]/, with: "").replacing(/⟨(\d+)⟩/) { "第\($0.1)題空格" })
    }

    /// 會考的註解是「address 地址」：點字典要查的只有英文那段
    private static let trims = CharacterSet.punctuationCharacters.union(.symbols)
        .union(CharacterSet(charactersIn: "\u{3000}"..."\u{9FFF}")).union(CharacterSet(charactersIn: "\u{FF00}"..."\u{FFEF}"))

    private var attributed: AttributedString {
        var out = AttributedString()
        var underlined = false
        func add(_ piece: String, link: URL?) {
            guard !piece.isEmpty else { return }
            var run = AttributedString(piece)
            run.link = link
            run.foregroundColor = .primary
            if underlined { run.underlineStyle = .single }
            out += run
        }
        for (l, line) in text.split(separator: "\n").enumerated() {
            if l > 0 { out += AttributedString("\n") }
            for (i, raw) in line.split(separator: " ").enumerated() {
                if i > 0 { add(" ", link: nil) }
                let s = String(raw)
                if let m = s.firstMatch(of: /⟨(\d+)⟩/), let n = Int(m.1) {
                    out += AttributedString(String(s[..<m.range.lowerBound]))
                    var b: AttributedString
                    if let (t, ok) = filled[n] {
                        b = AttributedString("(\(n)) \(t)")
                        b.foregroundColor = ok ? .hsnuSky : .hsnuMagenta
                    } else {
                        b = AttributedString(" (\(n)) ______")
                        b.foregroundColor = .hsnuNavy
                        if n == current { b.backgroundColor = .hsnuSkyFill }
                    }
                    b.inlinePresentationIntent = .stronglyEmphasized
                    out += b
                    out += AttributedString(String(s[m.range.upperBound...]))
                } else {
                    let word = s.replacing(/[‹›]/, with: "").trimmingCharacters(in: Self.trims)
                    let link = word.contains(/[A-Za-z]/)
                        ? word.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed).flatMap { URL(string: "juango-exam://w/\($0)") } : nil
                    var piece = ""
                    for ch in s {
                        if ch == "‹" || ch == "›" { add(piece, link: link); piece = ""; underlined = ch == "‹" } else { piece.append(ch) }
                    }
                    add(piece, link: link)
                }
            }
        }
        return out
    }
}
