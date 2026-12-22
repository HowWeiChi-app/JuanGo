import SwiftUI
import SwiftData

// MARK: - 分享成就

/// 360×640（輸出 1080×1920，限動尺寸）的成就圖：連續天數和等級最高的四枚徽章。上下留白給限動自己的介面。
private struct AchievementCard: View {
    let stats: Stats

    var body: some View {
        let best = BadgeKind.best(4, stats: stats)
        VStack(spacing: 0) {
            Text("捲字 JuanGo").font(.app(size: 17, .bold)).padding(.top, 72)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: String(stats.streak)).font(.app(size: 84, .bold))
                Text("天").font(.app(size: 30, .bold))
            }
            Text("連續學習").font(.app(size: 24, .bold))
            VStack(spacing: 20) {
                ForEach(0..<2, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(best[(row * 2)..<(row * 2 + 2)]) { k in medal(k) }
                    }
                }
            }
            .padding(.vertical, 18)
            .foregroundStyle(Color.primary)
            .background {
                let shape = RoundedRectangle(cornerRadius: Radius.section, style: .continuous)
                ZStack {
                    shape.fill(Color.primary.opacity(0.88)).offset(x: 4, y: 5)
                    shape.fill(Color.cardFill)
                    shape.strokeBorder(Color.primary.opacity(0.88), lineWidth: 3)
                }
            }
            .padding(.horizontal, 30).padding(.top, 26)
            Spacer(minLength: 0)
        }
        .foregroundStyle(Color.onAccent)
        .frame(width: 360, height: 640)
        .background(Color.themeAccent)
        .environment(\.colorScheme, .light)
    }

    private func medal(_ k: BadgeKind) -> some View {
        let v = BadgeKind.value(k.id, stats: stats)
        return VStack(spacing: 4) {
            MedalCoin(kind: k, tier: k.earned(for: v), size: 80)
            Text(k.title).font(.app(size: 14, .semibold))
            Text(verbatim: "\(v)").font(.app(size: 17, .bold))
        }
        .frame(maxWidth: .infinity)
    }
}

/// 按一下就把成就圖送進 Instagram 限動的編輯畫面，不經過預覽或存圖。回傳要顯示的提示（沒有就是 nil）。
/// iOS 直達限動一定要 Meta App ID（Info.plist 的 FacebookAppID）；還沒填時只能先開系統分享選單。
@MainActor
func shareAchievementToStory(_ stats: Stats) -> String? {
    let r = ImageRenderer(content: AchievementCard(stats: stats))
    r.scale = 3
    guard let image = r.uiImage else { return "無法分享" }
    switch InstagramStory.share(image) {
    case .opened: return nil
    case .notInstalled: return "此裝置未安裝 Instagram"
    case .noAppID: presentShareSheet([image]); return nil
    }
}

// MARK: - Celebration screens

struct StreakView: View {
    let stats: Stats
    var onContinue: () -> Void
    @State private var appear = false
    @State private var shareNotice: String?

    var body: some View {
        let streak = stats.streak
        VStack(spacing: 24) {
            HStack { Spacer(); SearchCircleButton(icon: "square.and.arrow.up", label: "分享到 Instagram 限動") { shareNotice = shareAchievementToStory(stats) } }
            Spacer()
            calendarPage(streak)
            weekStrip
            nextMedal(streak)
            Spacer()
            Button("繼續", action: onContinue)
                .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
        }
        .padding(24)
        .themedBackground()
        .onAppear { withAnimation(.spring(duration: 0.9, bounce: 0.35)) { appear = true } }
        .appAlert(shareNotice ?? "", isPresented: Binding(get: { shareNotice != nil }, set: { if !$0 { shareNotice = nil } })) { Button("好") {} }
    }

    /// JuanGo's own streak mark: a tear-off desk-calendar page that drops into place.
    private func calendarPage(_ streak: Int) -> some View {
        VStack(spacing: 0) {
            ZStack {
                Color.themeAccent
                HStack {
                    ForEach(0..<2, id: \.self) { _ in Circle().fill(Color.onAccent.opacity(0.85)).frame(width: 10, height: 10) }
                        .frame(maxWidth: .infinity)
                }
                .offset(y: -12)
                Text("連續學習").font(.app(.subheadline, .bold)).foregroundStyle(Color.onAccent).offset(y: 6)
            }
            .frame(height: 58)
            VStack(spacing: 0) {
                Text("\(streak)").font(.app(size: 96, .bold)).monospacedDigit()
                    .minimumScaleFactor(0.5).lineLimit(1).contentTransition(.numericText())
                Text("天").font(.app(.title3, .semibold)).foregroundStyle(.textSecondary)
            }
            .padding(.vertical, 18).padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
            .background(Color.cardFill)
        }
        .frame(width: 200)
        .outlinedHardShadow(radius: 26)
        .rotation3DEffect(.degrees(appear ? 0 : -80), axis: (x: 1, y: 0, z: 0), anchor: .top, perspective: 0.6)
        .opacity(appear ? 1 : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("連續學習 \(streak) 天")
    }

    /// The last seven days as squares: ticked when studied, today outlined.
    private var weekStrip: some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let days = (0..<7).reversed().map { cal.date(byAdding: .day, value: -$0, to: today)! }
        let fmt = Date.FormatStyle().weekday(.narrow).locale(.zh)
        return HStack(spacing: 0) {
            ForEach(days, id: \.self) { d in
                let done = stats.activeDays.contains(d)
                VStack(spacing: 6) {
                    Text(d.formatted(fmt)).font(.app(.caption2, .bold)).foregroundStyle(.textSecondary)
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(done ? Color.themeAccent : Color.secondary.opacity(0.12))
                        .overlay {
                            if done { LIcon("checkmark").font(.app(.subheadline, .bold)).foregroundStyle(Color.onAccent) }
                        }
                        .overlay {
                            if d == today && !done {
                                RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.themeAccent, lineWidth: 2)
                            }
                        }
                        .frame(width: 34, height: 40)
                }
                .frame(maxWidth: .infinity)   // 七格平均分，左右留白一樣
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(d.formatted(.dateTime.weekday(.wide).locale(.zh)))\(done ? "，有學習" : "")")
            }
        }
        .card(padding: 14)
    }

    /// The next streak medal, with how far there is still to go.
    private func nextMedal(_ streak: Int) -> some View {
        let kind = BadgeKind.all[0]
        let next = kind.next(for: streak)
        let tier = kind.earned(for: streak)
        let all = tier >= kind.tiers.count
        let previous = tier == 0 ? 0 : kind.tiers[tier - 1]
        let progress = all ? 1 : Double(streak - previous) / Double(max(1, next - previous))
        return HStack(spacing: 14) {
            MedalCoin(kind: kind, tier: all ? tier : tier + 1, size: 48).compositingGroup().opacity(all ? 1 : 0.55)
            VStack(alignment: .leading, spacing: 8) {
                Text(all ? "已取得所有連續勳章" : "再 \(next - streak) 天可取得第 \(tier + 1) 級連續勳章")
                    .font(.app(.subheadline, .semibold))
                ProgressView(value: progress).tint(Color.themeAccent)
            }
        }
        .frame(maxWidth: 320)
    }
}

struct SummaryView: View {
    let stats: Stats
    let roundCount: Int
    let results: [RoundResult]
    var onAgain: () -> Void
    var onDone: () -> Void
    /// Starts another round with only the given words (the ones missed this round).
    var onRetry: ([Word]) -> Void = { _ in }
    @Environment(AppSettings.self) private var settings
    @State fileprivate var detail: Word?

    var body: some View {
        let left = max(0, settings.goal - stats.newToday)
        let count = { (g: Grade) in results.filter { $0.grade == g }.count }
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("本輪已完成").font(.app(.largeTitle, .bold))
                        Text("共 \(roundCount) 個字・今天新學 \(stats.newToday) 個・連續 \(stats.streak) 天")
                            .font(.app(.subheadline, .semibold)).foregroundStyle(.textSecondary)
                    }
                    Spacer(minLength: 0)
                    IllusStamp(name: "IllusCelebrate", size: 48, filled: true)
                }
                .padding(.top, 26)
                HStack(spacing: 18) {
                    ScoreRing(good: count(.good), unsure: count(.unsure), again: count(.again)).frame(width: 136, height: 136)
                    VStack(spacing: 8) {
                        ForEach([Grade.good, .unsure, .again], id: \.self) { g in
                            let n = count(g)
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(g.ring)
                                    .overlay(Circle().strokeBorder(Color.inkOutline, lineWidth: 1))
                                    .frame(width: 10, height: 10)
                                Text(g.label)
                                    .font(.app(.subheadline, .semibold))
                                    .foregroundStyle(n > 0 ? g.ink : .secondary)
                                Spacer(minLength: 4)
                                Text("\(n)")
                                    .font(.app(.subheadline, .bold))
                                    .foregroundStyle(n > 0 ? g.ink : .secondary)
                                    .monospacedDigit()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                Capsule()
                                    .fill(n > 0 ? g.tint : Color.secondary.opacity(0.08))
                                    .overlay(Capsule().strokeBorder(Color.inkOutline.opacity(n > 0 ? 0.9 : 0.25), lineWidth: 1.2))
                            )
                        }
                    }
                }
                .card(padding: 18)
                if !settings.reminderAsked && !settings.reminderOn {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("是否開啟每日練習提醒？", pulso: "bell.badge.fill").font(.app(.headline))
                        Text("每天 \(settings.reminderText) 通知您，以維持複習不中斷。").font(.app(.subheadline)).foregroundStyle(.textSecondary)
                        HStack {
                            Button("暫不") { settings.reminderAsked = true }.buttonStyle(PillButtonStyle(height: 44))
                            Button("開啟提醒") { settings.reminderAsked = true; settings.reminderOn = true }
                                .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, height: 44, glass: true))
                        }
                    }.card()
                }
                // the words come before the badges: which ones were missed is what's worth a second look
                if !results.isEmpty { resultsCard }
                Text("成就").font(.app(.title3, .bold))
                HStack(alignment: .top) {
                    ForEach(BadgeKind.all.prefix(4)) { k in BadgeMedal(kind: k, value: BadgeKind.value(k.id, stats: stats), size: 68).frame(maxWidth: .infinity) }
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .sheet(item: $detail) { WordDetailSheet(word: $0) }
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 12) {
                Button("結束", action: onDone).buttonStyle(PillButtonStyle(height: 54)).frame(width: 110)
                Button(action: onAgain) {
                    // the goal part goes when it doesn't fit (large text), rather than cutting the words off
                    ViewThatFits { Text(left > 0 ? "再練一輪・目標還差 \(left) 字" : "再練一輪"); Text("再練一輪") }
                }
                    .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, height: 54, glass: true))
            }
            .padding(.horizontal, 20).padding(.vertical, 10)
            .bottomBarFade()
        }
    }
}

/// 固定在底部的按鈕：底下鋪頁面底色的漸層，捲到後面的內容淡掉，不會和按鈕疊在一起
private struct BottomBarFade: ViewModifier {
    @Environment(AppSettings.self) private var settings
    func body(content: Content) -> some View {
        let bg = settings.theme.background
        content.background {
            LinearGradient(stops: [.init(color: bg.opacity(0), location: 0), .init(color: bg.opacity(0.94), location: 0.22), .init(color: bg, location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .padding(.top, -20)
                .ignoresSafeArea(edges: .bottom)
        }
    }
}

extension View {
    func bottomBarFade() -> some View { modifier(BottomBarFade()) }
}

extension SummaryView {
    fileprivate var resultsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("這輪的字").font(.app(.headline, .bold))
                Spacer()
                ForEach([Grade.good, .unsure, .again], id: \.self) { g in
                    let n = results.filter { $0.grade == g }.count
                    if n > 0 { Text("\(g.label) \(n)").font(.app(.caption, .bold)).foregroundStyle(g.ink).padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Capsule().fill(g.tint)) }
                }
            }
            // missed words first, then unsure, then known; a row opens the word's page
            let order: [Grade: Int] = [.again: 0, .unsure: 1, .good: 2]
            let sorted = results.enumerated().sorted { (order[$0.element.grade] ?? 3, $0.offset) < (order[$1.element.grade] ?? 3, $1.offset) }.map(\.element)
            ForEach(sorted) { r in
                Button { detail = r.word } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.word.term).font(.app(.headline)).foregroundStyle(.primary)
                            Text(r.word.primaryMeaning).font(.app(.subheadline)).foregroundStyle(.textSecondary).lineLimit(1)
                        }
                        Spacer()
                        Text(levelNames[max(0, min(5, r.word.srsLevel))]).font(.app(.caption, .bold)).foregroundStyle(.tint)
                        Circle()
                            .fill(r.grade.ring)
                            .overlay(Circle().strokeBorder(Color.inkOutline, lineWidth: 1))
                            .frame(width: 11, height: 11)
                            .accessibilityLabel(r.grade.label)
                        LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                if r.id != sorted.last?.id { Divider() }
            }
            // practising just the missed words again is the usual next step; 再練一輪 redoes the whole list
            let missed = results.filter { $0.grade == .again }.map(\.word)
            if !missed.isEmpty {
                Button { onRetry(missed) } label: { Label("僅練習答錯的 \(missed.count) 個單字", pulso: "arrow.counterclockwise") }
                    .buttonStyle(PillButtonStyle(height: 44))
                    .padding(.top, 4)
            }
        }
        .card()
    }
}

struct RoundResult: Identifiable {
    let word: Word
    let grade: Grade
    var id: String { word.term }
}

extension Grade {
    var label: String { switch self { case .good: "會"; case .unsure: "不確定"; case .again: "不會" } }
    var tint: Color { switch self { case .good: .knowGreen; case .unsure: .unsureYellow; case .again: .againPink } }
    /// Strong version used in the score ring and legends.
    var ring: Color { switch self { case .good: .knowInk; case .unsure: .unsureInk; case .again: .themeAccent } }
    /// Readable text colour for the grade (the same inks as the grade buttons).
    var ink: Color { switch self { case .good: .knowInk; case .unsure: .unsureInk; case .again: .againInk } }
}

struct HistoryView: View {
    let logs: [ReviewLog]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    @AppStorage("ownBar") private var ownBar = true
    var body: some View {
        // one fetch for every row, not one per row (up to 500)
        let byTerm = Swift.Dictionary(((try? ctx.fetch(FetchDescriptor<Word>())) ?? []).map { ($0.term, $0) }, uniquingKeysWith: { a, _ in a })
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if logs.isEmpty {
                        EmptyState("尚無學習紀錄", icon: "clock").frame(maxWidth: .infinity).padding(.top, 40)
                    } else {
                        let groups = Swift.Dictionary(grouping: logs.prefix(500)) { Calendar.current.startOfDay(for: $0.date) }
                        ForEach(groups.keys.sorted(by: >), id: \.self) { day in
                            let dayLogs = groups[day]!
                            SectionBox(header: day.formatted(.dateTime.month().day().weekday().locale(.zh))) {
                                VStack(spacing: 0) {
                                    ForEach(Array(dayLogs.enumerated()), id: \.element.id) { i, l in
                                        if i > 0 { Divider() }
                                        // a row opens the word's page (a word deleted since then just shows the row)
                                        let w = byTerm[l.term]
                                        NavigationLink(value: w) {
                                            HStack {
                                                Text(l.term).font(.app(.headline)).foregroundStyle(.primary)
                                                if l.wasNew { Text("新字").font(.app(.caption2, .bold)).foregroundStyle(Color.themeAccent) }
                                                Spacer()
                                                // a result out of range (synced from a newer version, say) shows nothing rather than crashing
                                                if let g = Grade(rawValue: l.result) {
                                                    Text(g.label).font(.app(.subheadline, .semibold)).foregroundStyle(g.ink)
                                                }
                                                Text(l.date.formatted(.dateTime.hour().minute().locale(.zh))).font(.app(.caption)).foregroundStyle(.textSecondary)
                                                if w != nil {
                                                    LIcon("chevron.right").font(.app(.footnote, .semibold)).foregroundStyle(.textTertiary)
                                                }
                                            }
                                            .sectionRow().contentShape(Rectangle())
                                        }
                                        .buttonStyle(.press)
                                        .disabled(w == nil)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
            }
            .themedBackground(title: "學習紀錄")
            .navigationTitle("學習紀錄")
            .navigationDestination(for: Word.self) { WordDetailView(word: $0) }
            .ownBarItems([OwnBarButton(title: "完成", icon: "checkmark") { dismiss() }], back: false)
            .toolbar { if !ownBar { ToolbarItem(placement: .confirmationAction) { Button(role: .confirm) { dismiss() } } } }
        }
    }
}
