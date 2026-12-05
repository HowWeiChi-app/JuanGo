import SwiftUI
import SwiftData

struct ExploreTab: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var ctx
    @Query private var saved: [Word]

    @State private var deck: Deck = .recommended
    @State private var levels: Set<String> = []
    @State private var posFilter: String?
    @State private var feed: [DictEntry] = []
    @State private var deckSize = DeckSize()
    @State private var held: String?
    @State private var current: String?
    @State private var lookup: LookupTerm?
    @State private var listTarget: DictEntry?
    @State private var tipStep = 0
    // 自製工具列
    @AppStorage("ownBar") private var ownBar = true
    @State private var openDeck = false
    @State private var openFilter = false
    @State private var deckModel = LiquidMenuModel()
    @State private var filterModel = LiquidMenuModel()

    var body: some View {
        @Bindable var settings = settings
        // looked up once per redraw: each card used to scan every saved word
        let mine = Set(saved.filter(\.inMyWords).map(\.term))
        NavigationStack {
            // JuanGo deals the words as a horizontal deck: swipe sideways, with the neighbours peeking in.
            VStack(spacing: 12) {
            ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 12) {
                    ForEach(feed) { e in
                        ExploreCard(entry: e, isSaved: mine.contains(e.w),
                                    onToggle: { toggle(e) },
                                    onList: { listTarget = e },
                                    onLookup: { lookup = LookupTerm(term: $0) })
                            .containerRelativeFrame(.horizontal)
                            // beside iPhone Duo's vertical bars a resting neighbour would sit under the buttons:
                            // fade it out there; it fades in as it is swiped into place
                            .scrollTransition(.interactive) { [hide = deckSize.sideBar > 0] card, phase in
                                card.opacity(hide ? max(0, 1 - 1.5 * abs(phase.value)) : 1)
                            }
                            .id(e.w)
                    }
                    if feed.isEmpty {
                        EmptyState("沒有符合的單字", icon: "line.3.horizontal.decrease.circle", message: "調整篩選條件或換一個字庫。")
                            .containerRelativeFrame(.horizontal)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, deckMargin, for: .scrollContent)
            .onGeometryChange(for: DeckSize.self) { DeckSize(width: $0.size.width, sideBar: $0.safeAreaInsets.trailing) } action: { size in
                // folding or unfolding changes the card width: remember the card now, settle on it once laid out
                if deckSize.width > 0, held == nil, let id = current ?? feed.first?.w {
                    held = id
                    Task {
                        try? await Task.sleep(for: .milliseconds(500))
                        current = id
                        snap(proxy)
                        held = nil
                    }
                }
                deckSize = size
            }
            // one card per swipe, however hard the flick
            .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
            .scrollPosition(id: $current)
            .scrollIndicators(.hidden)
            // leaving the tab mid-swipe froze the deck between two cards: settle on the nearest one on the way out and back
            .onAppear { snap(proxy) }
            .onDisappear { snap(proxy) }
            }
            if let i = feed.firstIndex(where: { $0.w == current }) {
                Text("\(i + 1) / \(feed.count)").font(.app(.caption, .bold).monospacedDigit()).foregroundStyle(.secondary)
            }
            }
            .padding(.top, 6).padding(.bottom, 14)
            .navigationTitle(deck.rawValue).navigationBarTitleDisplayMode(.inline)
            .hingeCentered()
            .themedBackground(insetsScrollContent: false)
            .toolbar(ownBar ? .hidden : .automatic, for: .navigationBar)
            // above the cards rather than over them: at large text sizes the banner covered the word
            .safeAreaInset(edge: .top, spacing: 0) { if !settings.exploreTipsDone && !feed.isEmpty { tipBanner.padding(.horizontal, deckMargin).hingeCentered() } }
            // 後加的在外層：讓出標題的位置，提示橫幅才會排在它下面
            .safeAreaInset(edge: .top, spacing: 0) { // Duo 直式的工具列跟時間同一排，不用另外讓位
                if ownBar { Color.clear.frame(height: deckSize.width >= 600 && deckSize.sideBar == 0 ? 0 : 70) } }
            .toolbar {
                ToolbarItem(placement: .principal) { deckMenu }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    // same switch as 自動唸單字 in Settings; the icon shows its state
                    Button(settings.autoSpeak ? "關閉自動唸單字" : "開啟自動唸單字", pulso: settings.autoSpeak ? "speaker.wave.2.fill" : "speaker.slash.fill") {
                        settings.autoSpeak.toggle()
                    }
                    .id(settings.autoSpeak)   // the bar keeps a stale icon otherwise
                    .accessibilityValue(settings.autoSpeak ? "開" : "關")
                    filterMenu
                }
            }
            .overlay { if ownBar { ownToolbar } }
            .onAppear {
                if feed.isEmpty { rebuild() }
                // the first cards' sentences start right away, ahead of any background filling
                for e in feed.prefix(3) { ExampleStore.shared.request(e, priority: .soon) }
            }
            .onChange(of: deck) { rebuild() }
            .onChange(of: levels) { rebuild() }
            .onChange(of: posFilter) { rebuild() }
            .onChange(of: current) { old, new in
                if let new, settings.autoSpeak { Speech.say(new) }
                if old != nil, tipStep == 0 { tipStep = 1 }
                if let i = feed.firstIndex(where: { $0.w == new }) {
                    for e in feed.dropFirst(i + 1).prefix(3) { ExampleStore.shared.request(e, priority: .soon) }
                }
            }
            .sheet(item: $lookup) { WordConfirmSheet(term: $0.term) }
            .sheet(item: $listTarget) { e in AddToListSheet { list in Library.add(e, to: list, myWords: list == nil || isSaved(e), in: ctx) } }
        }
    }

    private nonisolated struct DeckSize: Equatable { var width: CGFloat = 0, sideBar: CGFloat = 0 }
    /// 28 on an ordinary iPhone; wider windows centre a card no wider than the other tabs' column
    private var deckMargin: CGFloat { max(28, (deckSize.width - 640) / 2) }

    private func snap(_ proxy: ScrollViewProxy) {
        guard let id = current ?? feed.first?.w else { return }
        var t = Transaction(); t.disablesAnimations = true
        // leading, not center: a card fills the width between the margins, and center counts the Duo's side bar
        withTransaction(t) { proxy.scrollTo(id, anchor: .leading) }
    }

    @ViewBuilder private var deckItems: some View {
        ForEach(Deck.allCases) { d in
            AppMenuRow(title: d.rawValue, subtitle: "\(Dictionary_.entries(deck: d).count) 個單字・\(d.subtitle)",
                       on: deck == d) { deck = d }
        }
    }

    private var deckMenu: some View {
        AppPopMenu {
            deckItems
        } label: {
            HStack(spacing: 4) {
                Text(deck.rawValue).font(.app(.headline, .bold))
                LIcon("chevron.up.chevron.down").font(.app(.caption, .bold)).foregroundStyle(.secondary)
            }
            .foregroundStyle(.primary)
        }
        .tint(.primary)
    }

    private var filterIcon: String {
        levels.isEmpty && posFilter == nil ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill"
    }

    private var filterMenu: some View {
        AppPopMenu {
            filterItems
        } label: {
            LIcon(filterIcon)
        }
        .accessibilityLabel("篩選")
    }

    @ViewBuilder private var filterItems: some View {
            AppMenuHeader("等級")
            ForEach(examLevels, id: \.self) { lv in
                AppMenuRow(title: levelLabel(lv), on: levels.contains(lv), closes: false) {
                    if levels.contains(lv) { levels.remove(lv) } else { levels.insert(lv) }
                }
            }
            AppMenuHeader("詞性")
            ForEach([("n.", "名詞"), ("v.", "動詞"), ("adj.", "形容詞"), ("adv.", "副詞")], id: \.0) { p, name in
                AppMenuRow(title: name, on: posFilter == p, closes: false) { posFilter = posFilter == p ? nil : p }
            }
            if !levels.isEmpty || posFilter != nil {
                Divider()
                AppMenuRow(title: "清除篩選", on: false) { levels = []; posFilter = nil }
            }
    }

    private var ownToolbar: some View {
        GeometryReader { geo in
            let insets = geo.safeAreaInsets
            // iPhone Duo 展開時工具列直排在右側欄
            let side = insets.trailing > 60
            let width = geo.size.width + insets.leading + insets.trailing
            let height = geo.size.height + insets.top + insets.bottom
            // 側欄裡系統膠囊的高度（試作先寫死）：折疊時上面多了相機，要低一些
            // Duo 直式：左上是空的，按鈕靠左、標題置中，跟右上的時間同高
            let level = !side && width >= 600 && insets.top > 60
            let barTop: CGFloat = side ? (width < 600 ? 174 : 124) : level ? 24 : insets.top + 4
            let titleTop: CGFloat = side ? 16 : level ? 24 : insets.top + 4
            let trailing: CGFloat = side ? 24 : 16
            let layout = side ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
            ZStack(alignment: .topLeading) {
                if openDeck || openFilter {
                    Color.black.opacity(0.001).onTapGesture { openDeck = false; openFilter = false }
                        .accessibilityLabel("關閉選單")
                }
                LiquidMorph(open: $openDeck, model: deckModel, size: CGSize(width: 136, height: 48), anchor: .top,
                            width: 280, maxHeight: height - titleTop - 24) {
                    Button { openDeck = true } label: {
                        HStack(spacing: 4) {
                            Text(deck.rawValue).font(.app(.subheadline, .bold))
                            LIcon("chevron.up.chevron.down").font(.app(.caption2, .bold)).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .modifier(LiquidPressSlide(open: $openDeck, model: deckModel))
                } items: { deckItems }
                // 跟卡片同一條中線（同 hingeCentered）：寬螢幕在整個畫面中央，窄的在扣掉側欄的內容區中央
                .frame(width: geo.size.width > 600 ? width : geo.size.width, alignment: .top)
                .offset(x: geo.size.width > 600 ? 0 : insets.leading, y: titleTop)
                .zIndex(openDeck ? 1 : 0)

                LiquidMorph(open: $openFilter, model: filterModel,
                            size: side ? CGSize(width: 48, height: 100) : CGSize(width: 100, height: 48),
                            anchor: level ? .topLeading : .topTrailing, maxHeight: height - barTop - 24) {
                    layout {
                        Button { settings.autoSpeak.toggle(); LiquidHaptic.press() } label: {
                            LIcon(settings.autoSpeak ? "speaker.wave.2.fill" : "speaker.slash.fill")
                                .frame(width: 48, height: 46).contentShape(Rectangle())
                        }
                        .accessibilityLabel(settings.autoSpeak ? "關閉自動唸單字" : "開啟自動唸單字")
                        Button { openFilter = true } label: {
                            LIcon(filterIcon).frame(width: 48, height: 46).contentShape(Rectangle())
                        }
                        .modifier(LiquidPressSlide(open: $openFilter, model: filterModel))
                        .accessibilityLabel("篩選")
                    }
                    .buttonStyle(LiquidSwell())
                    .font(.app(.title3))
                    .foregroundStyle(Color.themeAccent)
                } items: { filterItems }
                // 系統的分頁列永遠畫在上面：側欄打開時整塊往左讓開它
                .frame(width: level ? width : width - (side && openFilter ? insets.trailing : trailing),
                       alignment: level ? .topLeading : .topTrailing)
                .offset(x: level ? 28 : 0)      // 對齊卡片左緣
                .animation(.spring(duration: 0.42, bounce: 0.24), value: openFilter)
                .offset(y: barTop)
            }
            .frame(width: width, height: height, alignment: .topLeading)
            .ignoresSafeArea()
        }
    }

    private var tipBanner: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(tipStep == 0 ? "往左滑，看下一張" : "點兩下卡片，收進我的單字").font(.app(.subheadline, .bold))
                Text("\(tipStep + 1) / 2・操作一次即可進入下一步").font(.app(.caption)).opacity(0.7)
            }
            Spacer()
            Button(tipStep == 0 ? "略過" : "完成") { withAnimation { settings.exploreTipsDone = true } }
                .buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
        }
        .foregroundStyle(Color.onAccent)
        .tint(Color.onAccent.opacity(0.25))
        .padding(14)
        .background(RoundedRectangle(cornerRadius: Radius.section).fill(Color.themeAccent))
        .padding(.top, 6)
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    private func isSaved(_ e: DictEntry) -> Bool { saved.contains { $0.term == e.w && $0.inMyWords } }

    private func toggle(_ e: DictEntry) {
        if let w = Library.word(e.w, in: ctx), w.inMyWords {
            if w.lists.isEmpty && !w.favorite { Library.remove(w, in: ctx) } else { Library.unfile(w, from: nil); try? ctx.save() }
        } else {
            Library.add(e, in: ctx)
            if tipStep == 1 { withAnimation { settings.exploreTipsDone = true } }
        }
    }

    private func rebuild() {
        var pool = Dictionary_.entries(deck: deck)
        if !levels.isEmpty { pool = pool.filter { levels.contains($0.lv) } }
        if let posFilter { pool = pool.filter { $0.posTags.contains(posFilter) } }
        if deck == .recommended && levels.isEmpty {
            let i = examLevels.firstIndex(of: settings.level) ?? 2
            let near = Set(examLevels[max(0, i - 1)...min(examLevels.count - 1, i + 1)])
            let savedTerms = Set(saved.map(\.term))
            pool = pool.filter { near.contains($0.lv) && !savedTerms.contains($0.w) }.shuffled()
                + pool.filter { !near.contains($0.lv) }.shuffled()
        } else {
            // words not saved yet first: the point of exploring is finding new ones
            let mine = Set(saved.filter(\.inMyWords).map(\.term))
            pool = pool.filter { !mine.contains($0.w) }.shuffled() + pool.filter { mine.contains($0.w) }.shuffled()
        }
        #if DEBUG   // simulator testing: SIMCTL_CHILD_JUANGO_EXPLORE_FIRST=a,b,c puts those cards first, in that order; the demo account always starts with vehicle
        let first = ProcessInfo.processInfo.environment["JUANGO_EXPLORE_FIRST"] ?? UserDefaults.standard.string(forKey: "exploreFirst")
            ?? (Cloud.demoAccount ? "vehicle,journey,harvest,fluent" : "")
        for w in first.split(separator: ",").reversed() {
            if let i = pool.firstIndex(where: { $0.w == String(w) }) { pool.insert(pool.remove(at: i), at: 0) }
        }
        #endif
        feed = pool
        current = pool.first?.w
    }
}

struct ExploreCard: View {
    let entry: DictEntry
    let isSaved: Bool
    var onToggle: () -> Void
    var onList: () -> Void
    var onLookup: (String) -> Void
    @Environment(AppSettings.self) private var settings
    @State private var pop = false
    private var examples: ExampleStore { .shared }

    /// Headword, meanings and example. Centred on the card; scrolls when it doesn't fit (large text sizes),
    /// so the tags above and the buttons below stay put instead of being pushed off the card.
    @ViewBuilder private var middle: some View {
        // a fixed-height line, so the word sits at the same spot on every card
        Text(entry.w).font(.app(size: 44, .bold)).minimumScaleFactor(0.4).lineLimit(1)
            .frame(height: 56, alignment: .leading)
        HStack(spacing: 8) {
            SpeakButton(text: entry.w)
            if settings.exploreShowIPA && !entry.ipa.isEmpty { Text("/\(entry.ipa)/").foregroundStyle(.secondary) }
    }
    .font(.app(.subheadline))
    Text(entry.zh.prefix(3).joined(separator: "；")).font(.app(.title2, .bold)).lineLimit(2)
    VStack(alignment: .leading, spacing: 6) {
        if let ex = examples.example(for: entry) {
            TappableSentence(sentence: ex.en, highlight: entry.w, font: .app(.body, .medium), onTap: onLookup)
            if settings.showTranslation { Text(ex.zh).font(.app(.subheadline)).foregroundStyle(.secondary) }
        } else if let p = examples.partial(for: entry) {
            // streaming in from the on-device model
            Text(p.en).font(.app(.body, .medium))
            if settings.showTranslation && !p.zh.isEmpty { Text(p.zh).font(.app(.subheadline)).foregroundStyle(.secondary) }
        } else if examples.isGenerating(entry) {
            VStack(alignment: .leading, spacing: 8) {
                Text("The teacher discussed the issue of recycling with the whole class.")
                Text("老師與全班同學討論了回收的問題。").font(.app(.subheadline))
            }
            .redacted(reason: .placeholder)
            .phaseAnimator([0.35, 0.8]) { v, p in v.opacity(p) } animation: { _ in .easeInOut(duration: 0.8) }
        } else if !entry.def.isEmpty {
            TappableSentence(sentence: entry.def, highlight: "", font: .app(.subheadline), onTap: onLookup)
                .foregroundStyle(.secondary)
        }
        if let alt = entry.alt, !alt.isEmpty {
            Text("也寫作：\(alt.joined(separator: ", "))").font(.app(.caption)).foregroundStyle(.secondary)
        }
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(RoundedRectangle(cornerRadius: Radius.md).fill(Color.themeAccent.opacity(0.06)))
    .overlay(alignment: .leading) { Rectangle().fill(Color.themeAccent).frame(width: 3).padding(.vertical, 8) }
    similarWords
    }

    /// 相似字詞 under the example: three chips, each with its meaning (a neighbour in meaning can be an
    /// opposite, and the meaning shows which); a tap looks the word up.
    @ViewBuilder private var similarWords: some View {
        let similar = Dictionary_.similar(to: entry.w, meanings: entry.zh, pos: entry.pos)
        if !similar.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("相似字詞").font(.app(.caption, .bold)).foregroundStyle(.secondary)
                FlowLayout(spacing: 8, lineSpacing: 8) {
                    ForEach(similar) { s in
                        Button { onLookup(s.w) } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 5) {
                                Text(s.w).font(.app(.subheadline, .semibold)).foregroundStyle(.primary)
                                Text(s.zh.first ?? "").font(.app(.caption)).foregroundStyle(.secondary).lineLimit(1)
                            }
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(Capsule().fill(Color.themeAccent.opacity(0.08)))
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(s.w)，\(s.zh.first ?? "")")
                        .accessibilityHint("查這個字")
                    }
                }
            }
        }
    }

    /// A dictionary-entry card: level and part of speech on top, a serif headword, meanings, then the example in a quote block.
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                if !entry.lv.isEmpty, entry.lv != "—" { tag(levelLabel(entry.lv), filled: true) }
                if !entry.pos.isEmpty { tag(entry.pos, filled: false) }
                ExamYearsTag(term: entry.w)
                Spacer()
                if isSaved { Label("已收藏", pulso: "bookmark.fill").font(.app(.caption, .bold)).foregroundStyle(.tint) }
            }
            ViewThatFits(in: .vertical) {
                VStack(alignment: .leading, spacing: 14) { middle; Spacer(minLength: 0) }.padding(.top, 8)
                ScrollView { VStack(alignment: .leading, spacing: 14) { middle }.frame(maxWidth: .infinity, alignment: .leading) }
                    .scrollIndicators(.hidden)
                    // fade out at the bottom so the cut-off line reads as "scroll for more"
                    .contentMargins(.bottom, 28, for: .scrollContent)
                    .mask(VStack(spacing: 0) {
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 28)
                    })
            }
            HStack(spacing: 10) {
                Button(action: onList) { LIcon("folder.badge.plus").font(.app(.title3)) }
                    .buttonStyle(PillButtonStyle(foreground: .themeAccent, height: 52))
                    .frame(width: 64)
                    .accessibilityLabel("加入清單")
                Button(action: onToggle) {
                    Label(isSaved ? "從我的單字移除" : "收進我的單字", pulso: isSaved ? "bookmark.slash" : "bookmark.fill")
                }
                .buttonStyle(PillButtonStyle(fill: isSaved ? nil : .themeAccent, foreground: isSaved ? nil : .onAccent, height: 52))
            }
        }
        .padding(22)
        .background(RoundedRectangle(cornerRadius: Radius.section, style: .continuous).fill(Color.cardFill))
        .overlay {
            LIcon("bookmark.fill").font(.app(size: 80)).foregroundStyle(Color.themeAccent)
                .scaleEffect(pop ? 1.1 : 0.4).opacity(pop ? 0.9 : 0)
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            if !isSaved { onToggle() }
            withAnimation(.spring(duration: 0.3)) { pop = true }
            Task { try? await Task.sleep(for: .seconds(0.6)); withAnimation { pop = false } }
        }
        .sensoryFeedback(.success, trigger: isSaved) { _, new in new && settings.haptics }
        .task(id: entry.w) { examples.request(entry, urgent: true) }
    }

    private func tag(_ t: String, filled: Bool) -> some View {
        Text(t).font(.app(.caption, .bold))
            .foregroundStyle(filled ? Color.onAccent : Color.themeAccent)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: Radius.sm).fill(filled ? Color.themeAccent : Color.themeAccent.opacity(0.1)))
    }
}
