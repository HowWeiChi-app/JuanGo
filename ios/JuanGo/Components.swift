import SwiftUI
import SwiftData
import Translation

// MARK: - Flow layout for tappable sentences

struct FlowLayout: Layout {
    var spacing: CGFloat = 4
    var lineSpacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, lineH: CGFloat = 0, widest: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > maxW + 0.5 { y += lineH + lineSpacing; x = 0; lineH = 0 }
            x += s.width + spacing
            lineH = max(lineH, s.height)
            widest = max(widest, x - spacing)
        }
        // Take the whole offered width: returning exactly the widest line made placement (which compares
        // against these bounds) wrap a chip that measured as fitting, drawing it over the next section.
        return CGSize(width: proposal.width ?? widest, height: y + lineH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, lineH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > bounds.minX && x + s.width > bounds.maxX + 0.5 { y += lineH + lineSpacing; x = bounds.minX; lineH = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            lineH = max(lineH, s.height)
        }
    }
}

/// An example sentence where every English word can be tapped to look it up.
struct TappableSentence: View {
    let sentence: String
    var highlight: String = ""
    var font: Font? = nil   // nil = .app(.title3, .semibold)
    var onTap: (String) -> Void

    private var tokens: [(id: Int, text: String, word: String)] {
        sentence.split(separator: " ").enumerated().map { i, raw in
            let text = String(raw)
            let word = text.trimmingCharacters(in: .punctuationCharacters.union(.symbols))
            return (i, text, word)
        }
    }

    // One wrapping Text with a link per word: native line breaking keeps the measured
    // height right (a custom flow layout overlapped the translation below it).
    var body: some View {
        Text(attributed)
            .font(font ?? .app(.title3, .semibold))
            .lineSpacing(4)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.openURL, OpenURLAction { url in
                if let i = Int(url.lastPathComponent), tokens.indices.contains(i) { onTap(tokens[i].word) }
                return .handled
            })
            // VoiceOver would read a cloze's "____" as a run of underscores
            .accessibilityLabel(sentence.replacingOccurrences(of: "____", with: "空格"))
    }

    /// Tokens that are the word itself, found the same way the cloze finds it (studied for study, a phrase
    /// with sth in the middle): "keep the project alive" marks keep and alive, not the project.
    private var keyTokens: Set<Int> {
        guard !highlight.isEmpty, let p = WordMatch.pattern(for: highlight),
              let re = try? NSRegularExpression(pattern: p, options: .caseInsensitive) else { return [] }
        let ns = sentence as NSString
        guard let m = re.firstMatch(in: sentence, range: NSRange(location: 0, length: ns.length)) else { return [] }
        let gaps = (1..<max(1, m.numberOfRanges)).map { m.range(at: $0) }.filter { $0.location != NSNotFound }
        var keys = Set<Int>(), at = 0
        for (i, raw) in sentence.split(separator: " ").enumerated() {
            let r = ns.range(of: String(raw), range: NSRange(location: at, length: ns.length - at))
            at = r.location + r.length
            if NSIntersectionRange(r, m.range).length > 0, !gaps.contains(where: { NSIntersectionRange(r, $0).length > 0 }) { keys.insert(i) }
        }
        return keys
    }

    private var attributed: AttributedString {
        var out = AttributedString()
        let keys = keyTokens
        for (i, t) in tokens.enumerated() {
            if i > 0 { out += AttributedString(" ") }
            let isKey = keys.contains(i)
            var run = AttributedString(t.text)
            if !t.word.isEmpty { run.link = URL(string: "juango-word://word/\(i)") }
            run[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self] = .themeAccent
            run[AttributeScopes.SwiftUIAttributes.UnderlineStyleAttribute.self] =
                Text.LineStyle(pattern: isKey ? .solid : .dot, color: .themeAccent.opacity(isKey ? 0.9 : 0.35))
            if isKey { run.inlinePresentationIntent = .stronglyEmphasized }
            out += run
        }
        return out
    }
}

struct SpeakButton: View {
    let text: String
    var body: some View {
        Button { Speech.say(text) } label: { LIcon("speaker.wave.2.fill") }.accessibilityLabel("念出來")
            .buttonStyle(.plain)
            .foregroundStyle(.tint)
    }
}

struct Chip: View {
    let text: String
    var body: some View {
        Text(text).font(.app(.subheadline, .semibold))
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: Radius.md, style: .continuous).fill(Color.primary.opacity(0.06)))
    }
}

/// Identifiable wrapper so a looked-up term can drive `.sheet(item:)`.
struct LookupTerm: Identifiable { let term: String; var id: String { term } }

// MARK: - Confirm word sheet

/// "確認單字": shows a term with IPA and meanings; add to My Words / another list / edit details.
struct WordConfirmSheet: View {
    let term: String
    var destination: WordList? = nil
    var onAdded: ((Word) -> Void)? = nil

    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @State private var entry: DictEntry?
    @State private var chosen: [String] = []
    @State private var translating = false
    @State private var config: TranslationSession.Configuration?
    @State private var aiSource: String?
    @State private var showLists = false
    @State private var showEdit = false
    @State private var saved: Word?

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Text("確認單字").font(.app(.headline))
                Spacer()
                Button { dismiss() } label: { GlassCircleIcon(systemName: "xmark") }
                    .buttonStyle(.glass).buttonBorderShape(.circle)
            }
            Text(entry?.w ?? term).font(.app(size: 40, .semibold)).minimumScaleFactor(0.5).lineLimit(1)
            HStack(spacing: 10) {
                if let ipa = entry?.ipa, !ipa.isEmpty { Text("/\(ipa)/").foregroundStyle(.secondary) }
                SpeakButton(text: entry?.w ?? term)
            }
            meaningPicker
            if let aiSource, !translating {
                Text("由 \(aiSource) 翻譯，可能有誤").font(.app(.caption)).foregroundStyle(.tertiary)
            }
            Spacer(minLength: 0)
            if let saved, saved.inMyWords {
                Button { removeFromMyWords(saved) } label: { Text("取消加入") }
                    .buttonStyle(PillButtonStyle())
            } else {
                Button { add(myWords: true) } label: { Text(destination.map { "加入「\($0.name)」" } ?? "加入我的單字") }
                    .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
                    .disabled(entry == nil || translating)
            }
            Button { showLists = true } label: { Label("加入其他清單", pulso: "folder.badge.plus") }
                .buttonStyle(PillButtonStyle())
                .disabled(entry == nil)
            Button { showEdit = true } label: { Label("編輯詳細資料", pulso: "square.and.pencil") }
                .buttonStyle(PillButtonStyle(foreground: .secondary))
                .disabled(entry == nil)
        }
        .padding(22)
        .presentationDetents([.height(500), .large])
        .presentationBackground(.regularMaterial)
        .task { await load() }
        .translationTask(config) { session in
            defer { translating = false }
            guard let r = try? await session.translate(term) else { return }
            let m = r.targetText.trimmingCharacters(in: .whitespaces)
            entry = .custom(term, meaning: m)
            chosen = m.isEmpty ? [] : [m]
        }
        .sheet(isPresented: $showLists) {
            AddToListSheet { list in
                if let entry { saved = Library.add(entry, meanings: chosen, to: list, myWords: saved?.inMyWords ?? false, in: ctx) ?? saved }
            }
        }
        .sheet(isPresented: $showEdit) {
            if let entry {
                EditWordSheet(entry: entry, selected: chosen) { e, m in
                    self.entry = e; chosen = m
                }
            }
        }
    }

    @ViewBuilder private var meaningPicker: some View {
        if translating {
            ProgressView("正在翻譯…")
        } else if let entry, !entry.pos.isEmpty, entry.zh.count <= 1, let m = chosen.first {
            Text("\(entry.pos) \(m)").font(.app(.title3, .semibold)).foregroundStyle(.secondary)
        } else if let entry, entry.zh.count > 1 {
            AppPopMenu {
                ForEach(entry.zh, id: \.self) { m in
                    AppMenuRow(title: m, on: chosen.first == m) { chosen = [m] + entry.zh.filter { $0 != m } }
                }
                AppMenuRow(title: "選擇多個意思…", icon: "checklist") { showEdit = true }
            } label: {
                HStack(spacing: 4) { Text((aiSource != nil && !entry.pos.isEmpty ? entry.pos + " " : "") + (chosen.first ?? entry.zh[0])); LIcon("chevron.up.chevron.down").font(.app(.caption)) }
                    .font(.app(.title3, .semibold)).foregroundStyle(.secondary)
            }
        } else {
            Text(chosen.first ?? "找不到解釋，可以自己編輯")
                .font(.app(.title3, .semibold)).foregroundStyle(.secondary)
        }
    }

    private func load() async {
        saved = Library.word(term, in: ctx)
        if let saved {
            entry = DictEntry(w: saved.term, ipa: saved.ipa, pos: saved.pos, zh: saved.meanings, def: saved.definition,
                              ex: saved.example, exZh: saved.exampleZh, lv: saved.cefr)
            chosen = saved.meanings
        } else if let e = Dictionary_.lookup(term) {
            entry = e; chosen = e.zh
        } else {
            entry = .custom(term, meaning: "")
            translating = true
            // AI (the user's API / Apple Intelligence, when turned on) gives part of speech + several meanings; Apple Translation is the fallback
            let translator = WordTranslator.shared
            let source = translator.cached(term) == nil ? translator.providerName : "AI"
            if let r = await translator.translate(term) {
                entry = r.entry(for: term); chosen = r.meanings; aiSource = source
                translating = false
            } else {
                config = .init(source: .init(identifier: "en"), target: .init(identifier: "zh-Hant"))
            }
        }
    }

    private func add(myWords: Bool) {
        guard let entry else { return }
        guard let w = Library.add(entry, meanings: chosen, to: destination, myWords: myWords, in: ctx) else { return }
        saved = w
        onAdded?(w)
        dismiss()
    }

    private func removeFromMyWords(_ w: Word) {
        if w.lists.isEmpty && !w.favorite { Library.remove(w, in: ctx); saved = nil } else { Library.unfile(w, from: nil); try? ctx.save() }
    }
}

// MARK: - Add to list sheet

struct AddToListSheet: View {
    var onPick: (WordList?) -> Void
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WordList.createdAt) private var lists: [WordList]
    @State private var newName = ""
    @State private var creating = false
    @State private var search = ""
    private var shown: [WordList] { lists.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) } }

    var body: some View {
        NavigationStack {
            List {
                SearchRow(text: $search, prompt: "搜尋清單")
                Group {
                Section {
                    Button { creating = true } label: { Label("建立新清單", pulso: "plus.circle.fill").font(.app(.headline)) }
                }
                Section {
                    Button { onPick(nil); dismiss() } label: { Label("我的單字", pulso: "folder.fill") }
                    ForEach(shown) { l in
                        Button { onPick(l); dismiss() } label: {
                            LabeledContent { Text("\(l.words.count)") } label: { Label(l.name, pulso: "folder") }
                        }
                    }
                    .onDelete { idx in let rows = shown; Library.remove(idx.map { rows[$0] }, in: ctx) }
                }
            }.listRowBackground(Color.cardFill) }.themedBackground()
            .foregroundStyle(.primary)
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("加入其他清單")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消", pulso: "xmark") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { EditButton() }
            }
            .appAlert("建立新清單", isPresented: $creating) {
                TextField("清單名稱", text: $newName)
                Button("建立") {
                    let n = newName.trimmingCharacters(in: .whitespaces)
                    if WordList.isNewName(n, in: ctx) { ctx.insert(WordList(name: n)); try? ctx.save() }
                    newName = ""
                }
                .disabled(!WordList.isNewName(newName, in: ctx))
                Button("取消", role: .cancel) { newName = "" }
            }
        }
    }
}

// MARK: - Edit word details

struct EditWordSheet: View {
    @State var entry: DictEntry
    @State var selected: [String]
    var onSave: (DictEntry, [String]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var custom = ""

    var body: some View {
        NavigationStack {
            Form { Group {
                Section("單字") { TextField("單字", text: $entry.w).font(.app(.title3, .bold)).textInputAutocapitalization(.never) }
                Section("選擇要保留的意思") {
                    ForEach(Array(entry.zh.enumerated()), id: \.offset) { i, m in
                        Button { toggle(m) } label: {
                            HStack {
                                LIcon(selected.contains(m) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(selected.contains(m) ? Color.themeAccent : .secondary).font(.app(.title3))
                                VStack(alignment: .leading) {
                                    Text(m).font(.app(.headline))
                                    if !entry.pos.isEmpty { Text(entry.pos).font(.app(.caption)).foregroundStyle(.secondary) }
                                }
                                Spacer()
                                if i == 0 { Text("最常用").font(.app(.caption)).foregroundStyle(.secondary) }
                            }
                        }.foregroundStyle(.primary)
                    }
                    HStack {
                        TextField("新增自己的意思", text: $custom)
                        Button { addCustom() } label: { LIcon("plus.circle.fill").font(.app(.title2)) }.accessibilityLabel("新增這個意思")
                            .disabled(custom.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                Section("詞性與音標") {
                    TextField("詞性，如 n. / v. / adj.", text: $entry.pos)
                    TextField("音標", text: $entry.ipa)
                }
                Section("英文解釋") { TextField("Definition", text: $entry.def, axis: .vertical) }
                Section("例句") {
                    TextField("English example", text: $entry.ex, axis: .vertical)
                    TextField("中文翻譯", text: $entry.exZh, axis: .vertical)
                }
            }.listRowBackground(Color.cardFill) }.themedBackground()
            .navigationTitle("確認單字").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        entry.w = entry.w.lowercased().trimmingCharacters(in: .whitespaces)
                        onSave(entry, selected.isEmpty ? Array(entry.zh.prefix(1)) : selected)
                        dismiss()
                    }.disabled(entry.w.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func toggle(_ m: String) {
        if let i = selected.firstIndex(of: m) { selected.remove(at: i) } else { selected.append(m) }
    }
    private func addCustom() {
        let m = custom.trimmingCharacters(in: .whitespaces)
        guard !m.isEmpty else { return }
        entry.zh.append(m); selected.append(m); custom = ""
    }
}

// MARK: - Mastery ladder

/// Level names used across JuanGo (0 = not studied yet).
let levelNames = ["未學", "初見", "認得", "熟悉", "穩固", "精通"]

/// Six steps from 未學 to 精通; each column's height shows how many words sit on that step.
struct MasteryCard: View {
    let distribution: [Int]
    /// false inside a List section (the section is the card).
    var boxed = true
    @State private var showInfo = false

    var body: some View {
        Group {
            if boxed { ladder.card() } else { ladder }
        }
        .appAlert("熟練階梯", isPresented: $showInfo) {
            Button("好") {}
        } message: {
            Text("答「會」往上爬一階，答「不會」退一階。\n初見 翻卡片 → 認得 英翻中 → 熟悉 中翻英 → 穩固 克漏字 → 精通 拼單字。\n爬到精通並再答對一次，就算真正學會。")
        }
    }

    private var ladder: some View {
        let top = max(1, distribution.max() ?? 1)
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("熟練階梯").font(.app(.headline, .bold))
                Spacer()
                Button { showInfo = true } label: { LIcon("questionmark.circle") }.accessibilityLabel("說明").buttonStyle(.borderless).foregroundStyle(.secondary)
            }
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(0..<6, id: \.self) { i in
                    VStack(spacing: 6) {
                        Text("\(distribution[i])").font(.app(.caption, .bold)).monospacedDigit()
                        RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
                            .fill(i == 0 ? Color.secondary.opacity(0.18) : Color.themeAccent.opacity(0.25 + Double(i) * 0.15))
                            .frame(height: 8 + 62 * CGFloat(distribution[i]) / CGFloat(top))
                        Text(levelNames[i]).font(.app(.caption2, .semibold)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(levelNames[i]) \(distribution[i]) 個")
                }
            }
        }
    }
}

// MARK: - Achievement badge

/// JuanGo's achievement: a struck metal medal. The rim's metal climbs with the tier
/// (bronze, silver, gold, platinum, diamond); the face is the theme colour with a raised icon.
struct BadgeMedal: View {
    let kind: BadgeKind
    let value: Int
    var size: CGFloat = 64
    var body: some View {
        let tier = kind.earned(for: value)
        let earned = tier > 0
        VStack(spacing: 6) {
            MedalCoin(tier: tier, symbol: kind.symbol, size: size)
            HStack(spacing: 3) {
                ForEach(0..<kind.tiers.count, id: \.self) { i in
                    Capsule().fill(i < tier ? MedalCoin.metal(i + 1).mid : Color.secondary.opacity(0.25)).frame(width: 8, height: 3)
                }
            }
            Text(kind.title).font(.app(.caption2, .semibold)).foregroundStyle(.secondary)
            Text("\(value) / \(kind.next(for: value))").font(.app(.caption, .bold)).monospacedDigit()
        }
        // one element: "連續天數，第 1 級（共 5 級），1 / 3"
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(kind.title)，\(earned ? "第 \(tier) 級（共 \(kind.tiers.count) 級）" : "還沒達成")，\(value) / \(kind.next(for: value))")
    }
}

/// The medal itself. Tapping an earned one flips it round once.
struct MedalCoin: View {
    let tier: Int
    let symbol: String
    var size: CGFloat = 64
    @State private var spin = 0.0

    static func metal(_ tier: Int) -> (light: Color, mid: Color, dark: Color) {
        let m: [(UInt32, UInt32, UInt32)] = [
            (0xF2C29A, 0xC27C47, 0x7A4421),   // bronze
            (0xFFFFFF, 0xC3C9CF, 0x767E87),   // silver
            (0xFFF0A8, 0xDDAE34, 0x8E6610),   // gold
            (0xF2FAFF, 0xAFCBD8, 0x5F7D8B),   // platinum
            (0xF1E7FF, 0xB59DEE, 0x5A45A3),   // diamond
        ]
        let t = m[min(max(tier, 1), m.count) - 1]
        return (Color(hex: t.0), Color(hex: t.1), Color(hex: t.2))
    }

    var body: some View {
        let m = Self.metal(tier)
        ZStack {
            if tier > 0 {
                // rim: brushed metal catching the light at two points
                Circle().fill(AngularGradient(colors: [m.light, m.mid, m.dark, m.mid, m.light, m.mid, m.dark, m.mid, m.light], center: .center))
                // bevel down into the face
                Circle().inset(by: size * 0.085).fill(LinearGradient(colors: [m.dark, m.light], startPoint: .top, endPoint: .bottom))
                Circle().inset(by: size * 0.105).fill(Color.themeAccent)
                Circle().inset(by: size * 0.105)
                    .fill(LinearGradient(colors: [.white.opacity(0.34), .clear, .black.opacity(0.24)], startPoint: .topLeading, endPoint: .bottomTrailing))
                Circle().inset(by: size * 0.16).stroke(m.light.opacity(0.65), lineWidth: max(1, size * 0.018))
                LIcon(symbol).font(.app(size: size * 0.34, .bold))
                    .foregroundStyle(LinearGradient(colors: [.white, m.light], startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(0.35), radius: 0.5, x: 0, y: size * 0.02)
                // a soft highlight across the top
                Ellipse().fill(LinearGradient(colors: [.white.opacity(0.42), .white.opacity(0)], startPoint: .top, endPoint: .bottom))
                    .frame(width: size * 0.66, height: size * 0.36).offset(y: -size * 0.22)
            } else {
                Circle().fill(Color.secondary.opacity(0.12))
                Circle().inset(by: size * 0.1).stroke(Color.secondary.opacity(0.3), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                LIcon(symbol).font(.app(size: size * 0.34, .bold)).foregroundStyle(Color.secondary.opacity(0.55))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .compositingGroup()
        .shadow(color: .black.opacity(tier > 0 ? 0.25 : 0), radius: size * 0.05, y: size * 0.04)
        .rotation3DEffect(.degrees(spin), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
        .contentShape(Circle())
        .onTapGesture {
            guard tier > 0 else { return }
            withAnimation(.spring(duration: 0.9, bounce: 0.2)) { spin += 360 }
        }
    }
}

/// Square label for round icon buttons (back, close, share).
struct GlassCircleIcon: View {
    let systemName: String
    var body: some View {
        LIcon(systemName).font(.app(size: 17, .semibold))
            .frame(width: 29, height: 29)
    }
}

/// Score ring for the end of a round: the share of first answers that were 會.
struct ScoreRing: View {
    let good: Int, unsure: Int, again: Int
    @State private var shown = false
    var body: some View {
        let total = max(1, good + unsure + again)
        let parts: [(Double, Color)] = [(Double(good), .green.opacity(0.75)), (Double(unsure), .orange), (Double(again), .themeAccent)]
        ZStack {
            Circle().stroke(Color.secondary.opacity(0.12), lineWidth: 16)
            ForEach(0..<3, id: \.self) { k in
                let start = parts.prefix(k).map(\.0).reduce(0, +) / Double(total)
                let end = start + parts[k].0 / Double(total)
                Circle().trim(from: start, to: shown ? end : start)
                    .stroke(parts[k].1, style: StrokeStyle(lineWidth: 16, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: 0) {
                Text("\(Int((Double(good) / Double(total) * 100).rounded()))%").font(.app(size: 40, .bold))
                Text("一次就會").font(.app(.caption, .semibold)).foregroundStyle(.secondary)
            }
        }
        .onAppear { withAnimation(.easeOut(duration: 0.9)) { shown = true } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("一次就會 \(Int((Double(good) / Double(max(1, good + unsure + again)) * 100).rounded()))%：會 \(good) 個、不確定 \(unsure) 個、不會 \(again) 個")
    }
}

// MARK: - Menus and pickers in the app font
// The system's menus and compact date picker can't use the app font, and its pop-overs always have an arrow,
// so the menus are drawn here: a rounded card by the button.

/// A button whose pop-up is a list of `AppMenuRow`s: the app's replacement for `Menu`.
struct AppPopMenu<Items: View, Label: View>: View {
    /// which part of the button the menu lines up with
    var anchor: UnitPoint = .center
    @ViewBuilder let items: () -> Items
    @ViewBuilder let label: () -> Label
    @State private var open = false

    var body: some View {
        Button { setAppMenu($open, true) } label: { label() }
            .modifier(AppMenu(open: $open, anchor: anchor, items: items))
    }
}

extension View {
    /// Long press for a pop-up of `AppMenuRow`s: the app's replacement for `.contextMenu`.
    func appContextMenu<Items: View>(onOpen: @escaping () -> Void = {}, @ViewBuilder items: @escaping () -> Items) -> some View {
        modifier(AppContextMenu(onOpen: onOpen, items: items))
    }
}

private struct AppContextMenu<Items: View>: ViewModifier {
    let onOpen: () -> Void
    let items: () -> Items
    @State private var open = false

    private func show() { onOpen(); setAppMenu($open, true) }

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .gesture(AppLongPress(action: show))
            .accessibilityAction(named: "更多選項", show)
            .modifier(AppMenu(open: $open, items: items))
    }
}

/// UIKit's long press: it cancels the tap underneath and leaves scrolling alone.
private struct AppLongPress: UIGestureRecognizerRepresentable {
    let action: () -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer { UILongPressGestureRecognizer() }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        guard recognizer.state == .began else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        action()
    }
}

/// Where a menu's button is on screen, and what to do once the menu is gone.
@MainActor private final class AppMenuState {
    weak var view: UIView?
    var frame = CGRect.zero
    var then: (() -> Void)?
}

/// Reads the button's frame in the window, which is right in toolbars too.
private struct AppMenuSource: UIViewRepresentable {
    let state: AppMenuState

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.isUserInteractionEnabled = false
        state.view = v
        return v
    }

    func updateUIView(_ v: UIView, context: Context) { state.view = v }
}

/// The menu animates itself; the full-screen cover it sits in must not slide.
private func setAppMenu(_ open: Binding<Bool>, _ value: Bool) {
    var t = Transaction()
    t.disablesAnimations = true
    withTransaction(t) { open.wrappedValue = value }
}

/// Puts the menu over the whole screen, so no list row or sheet can clip it.
private struct AppMenu<Items: View>: ViewModifier {
    @Binding var open: Bool
    var anchor: UnitPoint = .center
    let items: () -> Items
    @State private var state = AppMenuState()

    func body(content: Content) -> some View {
        content
            .background(AppMenuSource(state: state))
            .onChange(of: open) { _, now in
                if now, let v = state.view { state.frame = v.convert(v.bounds, to: nil) }
            }
            .fullScreenCover(isPresented: $open, onDismiss: {
                // a sheet or an alert can't come up before the menu is gone
                let then = state.then
                state.then = nil
                if let then { Task { then() } }
            }) {
                AppMenuScreen(state: state, anchor: anchor, items: items) { setAppMenu($open, false) }
                    .presentationBackground(.clear)
            }
    }
}

private struct AppMenuScreen<Items: View>: View {
    let state: AppMenuState
    let anchor: UnitPoint
    let items: () -> Items
    let dismiss: () -> Void
    @State private var shown = false

    private func close(_ then: (() -> Void)?) {
        state.then = then
        withAnimation(.easeOut(duration: 0.12)) { shown = false } completion: { dismiss() }
    }

    var body: some View {
        GeometryReader { geo in
            let origin = geo.frame(in: .global).origin
            let source = state.frame.offsetBy(dx: -origin.x, dy: -origin.y)
            AppMenuPlacement(source: source, x: source.minX + source.width * anchor.x) {
                let list = VStack(alignment: .leading, spacing: 0, content: items).padding(.vertical, 8).frame(width: 260)
                let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
                ViewThatFits(in: .vertical) {
                    list
                    ScrollView { list }.frame(width: 260)
                }
                .font(.app(.body))
                .foregroundStyle(.primary)
                .clipShape(shape)
                .background(.regularMaterial, in: shape)
                .shadow(color: .black.opacity(0.18), radius: 24, y: 8)
                .scaleEffect(shown ? 1 : 0.92)
                .opacity(shown ? 1 : 0)
                .environment(\.appMenuClose, close)
            }
        }
        .background {
            Color.clear.contentShape(Rectangle()).ignoresSafeArea()
                .onTapGesture { close(nil) }
                .accessibilityLabel("關閉選單")
                .accessibilityAddTraits(.isButton)
        }
        .accessibilityAction(.escape) { close(nil) }
        .onAppear { withAnimation(.spring(duration: 0.25)) { shown = true } }
    }
}

/// Under the button, or above it when only that fits; always inside the screen.
private struct AppMenuPlacement: Layout {
    let source: CGRect
    let x: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let menu = subviews.first else { return }
        let gap: CGFloat = 6, margin: CGFloat = 12
        let tallest = bounds.height - margin * 2
        let ideal = menu.sizeThatFits(ProposedViewSize(width: nil, height: nil))
        let size = menu.sizeThatFits(ProposedViewSize(width: ideal.width, height: min(ideal.height, tallest)))
        let under = source.maxY + gap, over = source.minY - gap - size.height
        let top: CGFloat
        if under + size.height <= bounds.height - margin { top = max(margin, under) }
        else if over >= margin { top = min(over, bounds.height - margin - size.height) }
        else { top = bounds.height - source.maxY >= source.minY ? bounds.height - margin - size.height : margin }
        let left = min(max(x - size.width / 2, margin), bounds.width - margin - size.width)
        menu.place(at: CGPoint(x: bounds.minX + left, y: bounds.minY + top), proposal: ProposedViewSize(size))
    }
}

extension EnvironmentValues {
    /// Closes the menu a row is in, then runs the closure once it's gone.
    @Entry fileprivate var appMenuClose: ((_ then: (() -> Void)?) -> Void)? = nil
}

// MARK: - Alerts in the app font
// The system's alert can't use the app font. `appAlert` takes what `.alert` takes: a title, buttons and
// text fields, and a message.

extension View {
    func appAlert<A: View>(_ title: String, isPresented: Binding<Bool>, @ViewBuilder actions: @escaping () -> A) -> some View {
        modifier(AppAlert(title: title, isPresented: isPresented, actions: actions, message: { EmptyView() }))
    }

    func appAlert<A: View, M: View>(_ title: String, isPresented: Binding<Bool>, @ViewBuilder actions: @escaping () -> A,
                                    @ViewBuilder message: @escaping () -> M) -> some View {
        modifier(AppAlert(title: title, isPresented: isPresented, actions: actions, message: message))
    }

    func appAlert<T, A: View, M: View>(_ title: String, isPresented: Binding<Bool>, presenting data: T?,
                                       @ViewBuilder actions: @escaping (T) -> A,
                                       @ViewBuilder message: @escaping (T) -> M) -> some View {
        appAlert(title, isPresented: isPresented) {
            if let data { actions(data) }
        } message: {
            if let data { message(data) }
        }
    }
}

private struct AppAlert<A: View, M: View>: ViewModifier {
    let title: String
    @Binding var isPresented: Bool
    let actions: () -> A
    let message: () -> M
    @State private var cover = false
    @State private var state = AppMenuState()

    func body(content: Content) -> some View {
        content
            .onChange(of: isPresented, initial: true) { _, now in setAppMenu($cover, now) }
            .fullScreenCover(isPresented: $cover, onDismiss: finish) {
                AppAlertScreen(title: title, actions: actions, message: message) { then in
                    state.then = then
                    setAppMenu($cover, false)
                }
                .presentationBackground(.clear)
            }
    }

    /// The button's action runs once the card is gone, and before the caller hears that it closed, so the
    /// action still sees what was being asked about.
    private func finish() {
        guard let then = state.then else { return }
        state.then = nil
        Task { then(); isPresented = false }
    }
}

private struct AppAlertScreen<A: View, M: View>: View {
    let title: String
    let actions: () -> A
    let message: () -> M
    let close: (@escaping () -> Void) -> Void
    @State private var shown = false

    var body: some View {
        let card = VStack(spacing: 16) {
            VStack(spacing: 6) {
                Text(title).font(.app(.headline))
                VStack(spacing: 4, content: message).font(.app(.subheadline)).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            Group(subviews: actions()) { items in
                AppAlertStack {
                    items
                    if items.isEmpty { Button("好", role: .cancel) {} }
                }
            }
            .textFieldStyle(.roundedBorder)
            .buttonStyle(AppAlertButton(close: close))
        }
        .padding(18)
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        ZStack {
            Color.black.opacity(shown ? 0.3 : 0).ignoresSafeArea()
            ViewThatFits(in: .vertical) {
                card
                ScrollView { card }
            }
            .frame(width: 300)
            .font(.app(.body))
            .clipShape(shape)
            .background(.regularMaterial, in: shape)
            .scaleEffect(shown ? 1 : 1.08)
            .opacity(shown ? 1 : 0)
            .padding(.vertical, 24)
        }
        .accessibilityAddTraits(.isModal)
        .onAppear { withAnimation(.easeOut(duration: 0.18)) { shown = true } }
    }
}

private struct AppAlertButton: PrimitiveButtonStyle {
    let close: (@escaping () -> Void) -> Void

    func makeBody(configuration: Configuration) -> some View {
        let role = configuration.role
        Button { close { configuration.trigger() } } label: {
            configuration.label
                .font(.app(.body, .semibold))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 46)
                .foregroundStyle(role == .destructive ? Color.red : role == .cancel ? Color.primary : Color.themeAccent)
                .background(Capsule().fill(Color.primary.opacity(0.08)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .layoutValue(key: AppAlertCancel.self, value: role == .cancel)
    }
}

private struct AppAlertCancel: LayoutValueKey {
    static let defaultValue = false
}

/// Buttons and fields in the order written, except cancel, which goes last as in the system's alert.
private struct AppAlertStack: Layout {
    private let gap: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        let heights = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
        return CGSize(width: width, height: heights.reduce(0, +) + gap * CGFloat(max(0, heights.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for v in subviews.filter({ !$0[AppAlertCancel.self] }) + subviews.filter({ $0[AppAlertCancel.self] }) {
            let p = ProposedViewSize(width: bounds.width, height: nil)
            v.place(at: CGPoint(x: bounds.minX, y: y), proposal: p)
            y += v.sizeThatFits(p).height + gap
        }
    }
}

struct AppMenuHeader: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title).font(.app(.footnote, .semibold)).foregroundStyle(.secondary)
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }
}

struct AppMenuRow: View {
    let title: String
    var subtitle: String? = nil
    /// set for a row that does something rather than picks a value; shown where the checkmark goes
    var icon: String? = nil
    var on = false
    var destructive = false
    /// false for rows where more than one can be picked
    var closes = true
    let action: () -> Void
    @Environment(\.appMenuClose) private var close

    var body: some View {
        Button {
            // an action waits for the menu to go; a choice shows at once
            if closes, icon != nil {
                close?(action)
            } else {
                action()
                if closes { close?(nil) }
            }
        } label: {
            HStack(spacing: 10) {
                LIcon(icon ?? "checkmark").font(.app(.subheadline, .semibold)).opacity(icon != nil || on ? 1 : 0).frame(width: 20)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.app(.body))
                    if let subtitle { Text(subtitle).font(.app(.caption)).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16).padding(.vertical, 6)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .foregroundStyle(destructive ? Color.red : Color.primary)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// One choice out of a few; picking closes the pop-up.
struct AppChoices<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(label: String, value: Value)]

    var body: some View {
        ForEach(options, id: \.value) { o in
            AppMenuRow(title: o.label, on: o.value == selection) { selection = o.value }
        }
    }
}

/// A list row that picks one value, with the whole row tappable.
struct AppMenuPicker<Value: Hashable>: View {
    let title: String
    var icon: String? = nil
    @Binding var selection: Value
    let options: [(label: String, value: Value)]

    private var current: String { options.first { $0.value == selection }?.label ?? "" }

    var body: some View {
        AppPopMenu(anchor: UnitPoint(x: 0.85, y: 0.5)) {
            AppChoices(selection: $selection, options: options)
        } label: {
            HStack(spacing: 12) {
                if let icon {
                    Label { Text(title) } icon: { LIcon(icon).foregroundStyle(.tint) }
                } else {
                    Text(title)
                }
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    Text(current).lineLimit(1)
                    LIcon("chevron.up.chevron.down").font(.app(.footnote, .medium))
                }
                .foregroundStyle(Color.secondary)
            }
            .font(.app(.body))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A list row for a date or a time. The value is in the app font; the calendar and wheels are iOS's own.
struct AppDateRow: View {
    let title: String
    @Binding var date: Date
    var earliest: Date = .distantPast
    var time = false
    @State private var open = false

    private var current: String {
        date.formatted(Date.FormatStyle(date: time ? .omitted : .long, time: time ? .shortened : .omitted, locale: .zh))
    }

    var body: some View {
        Button { open = true } label: {
            HStack(spacing: 12) {
                Text(title)
                Spacer(minLength: 0)
                Text(current).lineLimit(1)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(.quaternary, in: .capsule)
            }
            .font(.app(.body))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // a short sheet: the calendar is too wide for a pop-up beside the row
        .sheet(isPresented: $open) {
            NavigationStack {
                Group {
                    if time {
                        DatePicker(title, selection: $date, displayedComponents: .hourAndMinute)
                            .datePickerStyle(.wheel)
                    } else {
                        DatePicker(title, selection: $date, in: earliest..., displayedComponents: .date)
                            .datePickerStyle(.graphical)
                    }
                }
                .labelsHidden()
                .tint(Color.themeAccent)
                .padding(.horizontal, 16)
                .frame(maxHeight: .infinity, alignment: .top)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button(role: .confirm) { open = false } } }
            }
            .presentationDetents([.height(time ? 320 : 480)])
        }
    }
}
