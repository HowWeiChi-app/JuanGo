import SwiftUI
import SwiftData

struct ExploreTab: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var ctx
    @Environment(\.tabBarScrollMargin) private var tabBarScrollMargin
    @Query private var saved: [Word]

    @State private var deck: Deck = .recommended
    @State private var levels: Set<String> = []
    @State private var posFilter: String?
    @State private var feed: [DictEntry] = []
    @State private var deckSize = DeckSize()
    @State private var current: String?
    /// 每重排一次加一：字卡整排換新，從第一張開始
    @State private var shuffles = 0
    @State private var speaking: Task<Void, Never>?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lookup: LookupTerm?
    @State private var listTarget: DictEntry?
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
            VStack(spacing: 10) {
                if !feed.isEmpty {
                    wordRibbon(mine: mine)
                        // 水平捲動會延伸進側邊 safe area：Duo 上會捲到時間那一欄底下
                        .padding(.trailing, deckSize.sideBar > 60 ? 8 : 0)
                }
                if let idx = currentIndex, feed.indices.contains(idx) {
                    pager(mine: mine)
                    Text("\(idx + 1) / \(feed.count)")
                        .font(.app(.caption, .bold).monospacedDigit())
                        .foregroundStyle(.textSecondary)
                } else {
                    EmptyState("沒有符合的單字", icon: "line.3.horizontal.decrease.circle", message: "請調整篩選條件或選擇其他字庫。")
                        .padding(.horizontal, deckMargin)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .onGeometryChange(for: DeckSize.self) { DeckSize(width: $0.size.width.rounded(), sideBar: $0.safeAreaInsets.trailing.rounded()) } action: { deckSize = $0 }
            .padding(.top, 4).padding(.bottom, tabBarScrollMargin > 0 ? 58 : 12)
            .navigationTitle(deck.rawValue).navigationBarTitleDisplayMode(.inline)
            .hingeCentered()
            .themedBackground(insetsScrollContent: false, tabRoot: true)
            .toolbar(ownBar ? .hidden : .automatic, for: .navigationBar)
            // 讓出上方自製工具列的位置（Duo 直式的工具列跟時間同一排，不用另外讓位）
            .safeAreaInset(edge: .top, spacing: 0) {
                if ownBar { Color.clear.frame(height: deckSize.width >= 600 && deckSize.sideBar == 0 ? 0 : 70) } }
            .toolbar {
                ToolbarItem(placement: .principal) { deckMenu }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    // same switch as 自動唸單字 in Settings; the icon shows its state
                    Button(settings.autoSpeak ? "關閉自動朗讀單字" : "開啟自動朗讀單字", pulso: settings.autoSpeak ? "speaker.wave.2.fill" : "speaker.slash.fill") {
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
            .onChange(of: current) { _, new in
                // 滑過一半就換選中的字，但停下來才唸：滑到一半又滑回來不會唸錯字
                speaking?.cancel()
                if let new, settings.autoSpeak {
                    speaking = Task {
                        try? await Task.sleep(for: .milliseconds(250))
                        if !Task.isCancelled { Speech.say(new) }
                    }
                }
                if let i = feed.firstIndex(where: { $0.w == new }) {
                    for e in feed.dropFirst(i + 1).prefix(3) { ExampleStore.shared.request(e, priority: .soon) }
                }
            }
            .sheet(item: $lookup) { WordConfirmSheet(term: $0.term) }
            .sheet(item: $listTarget) { e in AddToListSheet { list in Library.add(e, to: list, myWords: list == nil || isSaved(e), in: ctx) } }
        }
    }

    private nonisolated struct DeckSize: Equatable { var width: CGFloat = 0, sideBar: CGFloat = 0 }
    /// 20 on an ordinary iPhone; wider windows centre the specimen column
    private var deckMargin: CGFloat { max(20, (deckSize.width - 640) / 2) }

    /// 0 on an ordinary iPhone; on a wide window the word ribbon stops just outside the card's edges
    private var ribbonInset: CGFloat { deckMargin > 20 ? deckMargin - 16 : 0 }

    private var currentIndex: Int? {
        if let current, let i = feed.firstIndex(where: { $0.w == current }) { return i }
        return feed.isEmpty ? nil : 0
    }

    private func step(_ delta: Int) {
        guard let i = currentIndex else { return }
        let next = i + delta
        guard feed.indices.contains(next) else { return }
        show(feed[next].w)
    }

    /// 隔壁的字滑過去；從索引帶跳到遠的字直接換，不一路捲過去
    private func show(_ w: String) {
        guard w != current, let from = currentIndex, let to = feed.firstIndex(where: { $0.w == w }) else { return }
        withAnimation(abs(to - from) == 1 && !reduceMotion ? .snappy(duration: 0.28) : nil) { current = w }
    }

    /// 字卡一頁一張，用系統的分頁捲動：跟著手指走，下一張從旁邊接著進來，輕撥也順著滑過去
    private func pager(mine: Set<String>) -> some View {
        ScrollView(.horizontal) {
            // 間距是側欄的寬度（一般手機是 0）：Duo 上隔壁那張才不會露在時間那一欄底下
            LazyHStack(spacing: max(0, deckSize.sideBar)) {
                ForEach(feed) { e in
                    ExploreCard(entry: e, isSaved: mine.contains(e.w),
                                canPrev: e.w != feed.first?.w, canNext: e.w != feed.last?.w,
                                onPrev: { step(-1) },
                                onNext: { step(1) },
                                onToggle: { toggle(e) },
                                onList: { listTarget = e },
                                onLookup: { lookup = LookupTerm(term: $0) })
                        .padding(.horizontal, deckMargin)
                        .padding(.vertical, 4)   // 陰影的位置，不然會被捲動範圍切掉
                        .containerRelativeFrame([.horizontal, .vertical])
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
        .scrollPosition(id: Binding(get: { current }, set: { if let new = $0 { current = new } }))
        .scrollIndicators(.hidden)
        .id(shuffles)
        .padding(.vertical, -4)
        // 導覽亮起的位置：放在外面，不然滑動時會有兩張卡搶同一個
        .background { Color.clear.tourSpot("explore").padding(.horizontal, deckMargin) }
    }

    /// 頂部單字索引帶：可預覽並直接點選跳字，取代盲抽式左右露邊滑卡
    private func wordRibbon(mine: Set<String>) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 8) {
                    ForEach(feed) { e in
                        let selected = e.w == (current ?? feed.first?.w)
                        let saved = mine.contains(e.w)
                        Button {
                            show(e.w)
                        } label: {
                            HStack(spacing: 4) {
                                Text(e.w)
                                    .font(.app(.subheadline, selected ? .semibold : .regular))
                                    .lineLimit(1)
                                if saved {
                                    LIcon("bookmark.fill")
                                        .font(.app(.caption2))
                                        .foregroundStyle(selected ? Color.onAccent : Color.themeAccent)
                                }
                            }
                            .foregroundStyle(selected ? Color.onAccent : .primary)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .frame(minHeight: 38)
                        }
                        .buttonStyle(OutlinedCardButtonStyle(fill: selected ? Color.themeAccent : Color.cardFill, corner: 22, shadowOffset: CGSize(width: 1, height: 1.5)))
                        .id(e.w)
                    }
                }
            }
            .contentMargins(.horizontal, deckMargin - ribbonInset, for: .scrollContent)
            .scrollIndicators(.hidden)
            .frame(height: 44)
            // 寬螢幕：跟卡片同寬，超出的部分在卡片邊外淡掉，不滿版捲到側欄旁
            .mask {
                let fade: CGFloat = ribbonInset > 0 ? 16 : 0
                HStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: fade)
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: fade)
                }
            }
            .padding(.horizontal, ribbonInset)
            .onChange(of: current) { _, new in
                guard let new else { return }
                withAnimation(.snappy(duration: 0.25)) { proxy.scrollTo(new, anchor: .center) }
            }
        }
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
                LIcon("chevron.up.chevron.down").font(.app(.caption, .bold))
            }
            .foregroundStyle(Color.themeAccent)   // 按鈕一律主題色
        }
        .buttonStyle(.press)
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
            // 側欄時跟分頁列同一條中線（膠囊右邊另有 1.5 的陰影）
            let trailing: CGFloat = side ? 22.5 : 16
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
                            LIcon("chevron.up.chevron.down").font(.app(.caption2, .bold)).foregroundStyle(.textSecondary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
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
                        .accessibilityLabel(settings.autoSpeak ? "關閉自動朗讀單字" : "開啟自動朗讀單字")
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

    private func isSaved(_ e: DictEntry) -> Bool { saved.contains { $0.term == e.w && $0.inMyWords } }

    private func toggle(_ e: DictEntry) {
        if let w = Library.word(e.w, in: ctx), w.inMyWords {
            if w.lists.isEmpty && !w.favorite { Library.remove(w, in: ctx) } else { Library.unfile(w, from: nil); try? ctx.save() }
        } else {
            Library.add(e, in: ctx)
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
        shuffles += 1
    }
}

/// 字卡左上角的標籤（級數、詞性、考過的年份）。字級和高度都一樣，中文和英文字型的行高不同也對得齊
struct CardTag: View {
    let text: String
    let color: Color
    let fill: Color
    @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 28
    var body: some View {
        Text(text).font(.app(.subheadline, .bold)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, 10).frame(height: height)
            // 和卡片的角同心：標籤的圓角＋卡片內距＝卡片的圓角
            .background(RoundedRectangle(cornerRadius: Radius.section - ExploreCard.padding, style: .continuous).fill(fill))
    }
}

/// 詞性（練習、探索）：淡色底配正文的顏色，每個主題、深淺色都看得清楚
struct CardPosTag: View {
    let text: String
    var body: some View { CardTag(text: text, color: .primary, fill: .themeAccent.opacity(0.18)).fixedSize() }
}

struct ExploreCard: View {
    static let padding: CGFloat = 16
    let entry: DictEntry
    let isSaved: Bool
    let canPrev: Bool
    let canNext: Bool
    var onPrev: () -> Void
    var onNext: () -> Void
    var onToggle: () -> Void
    var onList: () -> Void
    var onLookup: (String) -> Void
    @Environment(AppSettings.self) private var settings
    private var examples: ExampleStore { .shared }

    /// Headword, meanings and example. Centred on the card; scrolls when it doesn't fit (large text sizes),
    /// so the tags above and the buttons below stay put instead of being pushed off the card.
    @ViewBuilder private var middle: some View {
        // a fixed-height line, so the word sits at the same spot on every card
        Text(entry.w).font(.app(size: 42, .semibold)).minimumScaleFactor(0.4).lineLimit(1)
            .frame(height: 56, alignment: .leading)
        HStack(spacing: 8) {
            SpeakButton(text: entry.w)
            if settings.exploreShowIPA && !entry.ipa.isEmpty { Text("/\(entry.ipa)/").foregroundStyle(.textSecondary) }
    }
    .font(.app(.subheadline))
    Text(entry.zh.prefix(3).joined(separator: "；")).font(.app(.title2, .semibold)).lineLimit(2)
    VStack(alignment: .leading, spacing: 6) {
        if let ex = examples.example(for: entry) {
            TappableSentence(sentence: ex.en, highlight: entry.w, font: .app(.title3, .medium), onTap: onLookup)
            if settings.showTranslation { Text(ex.zh).font(.app(.subheadline)).foregroundStyle(.textSecondary) }
        } else if let p = examples.partial(for: entry) {
            // streaming in from the on-device model
            Text(p.en).font(.app(.body, .medium))
            if settings.showTranslation && !p.zh.isEmpty { Text(p.zh).font(.app(.subheadline)).foregroundStyle(.textSecondary) }
        } else if examples.isGenerating(entry) {
            VStack(alignment: .leading, spacing: 8) {
                Text("The teacher discussed the issue of recycling with the whole class.")
                Text("老師與全班同學討論了回收的問題。").font(.app(.subheadline))
            }
            .redacted(reason: .placeholder)
            .phaseAnimator([0.35, 0.8]) { v, p in v.opacity(p) } animation: { _ in .easeInOut(duration: 0.8) }
        } else if !entry.def.isEmpty {
            TappableSentence(sentence: entry.def, highlight: "", font: .app(.subheadline), onTap: onLookup)
                .foregroundStyle(.textSecondary)
        }
        if let alt = entry.alt, !alt.isEmpty {
            Text("也寫作：\(alt.joined(separator: ", "))").font(.app(.caption)).foregroundStyle(.textSecondary)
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
                Text("相似字詞").font(.app(.caption, .bold)).foregroundStyle(.textSecondary)
                FlowLayout(spacing: 8, lineSpacing: 8) {
                    ForEach(similar) { s in
                        let meaning = Dictionary_.matchingMeaning(of: s, for: entry.zh)
                        Button { onLookup(s.w) } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 5) {
                                Text(s.w).font(.app(.subheadline, .semibold)).foregroundStyle(.primary)
                                PosChip(text: s.pos)
                                Text(meaning).font(.app(.caption)).foregroundStyle(.textSecondary).lineLimit(1)
                            }
                            .padding(.horizontal, 12).padding(.vertical, 7)
                        }
                        .buttonStyle(OutlinedCardButtonStyle(corner: 20))
                        .accessibilityLabel("\(s.w)，\(meaning)")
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
                if !entry.lv.isEmpty, entry.lv != "—" { CardTag(text: levelLabel(entry.lv), color: .onAccent, fill: .themeAccent).fixedSize() }
                if !entry.pos.isEmpty { CardPosTag(text: entry.pos) }
                ExamYearsTag(term: entry.w, onCard: true)
                Spacer(minLength: 0)
                if isSaved { Label("已收藏", pulso: "bookmark.fill").font(.app(.caption, .bold)).foregroundStyle(Color.themeAccent) }
                Button(action: onList) {
                    LIcon("folder.badge.plus")
                        .font(.app(.body))
                        .foregroundStyle(Color.themeAccent)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .padding(.vertical, -8).padding(.trailing, -8)
                .accessibilityLabel("加入清單")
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
                Button(action: onPrev) { LIcon("chevron.left").font(.app(.headline, .semibold)) }
                    .buttonStyle(PillButtonStyle(height: 52))
                    .frame(width: 52)
                    .disabled(!canPrev)
                    .accessibilityLabel("上一個單字")
                Button(action: onToggle) {
                    Label(isSaved ? "從我的單字移除" : "加入我的單字", pulso: isSaved ? "bookmark.slash" : "bookmark.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle(fill: isSaved ? nil : .themeAccent, foreground: isSaved ? nil : .onAccent, height: 52))
                Button(action: onNext) { LIcon("chevron.right").font(.app(.headline, .semibold)) }
                    .buttonStyle(PillButtonStyle(height: 52))
                    .frame(width: 52)
                    .disabled(!canNext)
                    .accessibilityLabel("下一個單字")
            }
        }
        .card(padding: Self.padding, radius: Radius.section)
        .sensoryFeedback(.success, trigger: isSaved) { _, new in new && settings.haptics }
        .task(id: entry.w) { examples.request(entry, urgent: true) }
    }
}
