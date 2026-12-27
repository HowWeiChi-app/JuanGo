import SwiftUI
import SwiftData

// MARK: - Session

struct SessionView: View {
    @Bindable var engine: SessionEngine
    let title: String
    var onClose: () -> Void
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var ctx
    @State private var showRules = false
    @State private var detail: Word?
    @State private var gradeTick = 0
    @State private var confirmExit = false
    @State private var showSettings = false

    @AppStorage("ownBar") private var ownBar = true
    @ViewBuilder private var moreItems: some View {
        AppMenuRow(title: "學習規則", icon: "questionmark.circle") { showRules = true }
        AppMenuRow(title: "設定", icon: "slider.horizontal.3") { showSettings = true }
    }

    var body: some View {
        NavigationStack {
            page
                .readableColumn().hingeCentered()
                .navigationBarTitleDisplayMode(.inline)
                .ownLeadingButton(icon: "xmark", label: "關閉") { confirmExit = true }
                .toolbar {
                    if !ownBar {
                        ToolbarItem(placement: .cancellationAction) { Button(role: .close) { confirmExit = true } }
                        ToolbarItem(placement: .primaryAction) {
                            AppPopMenu { moreItems } label: {
                                Label("更多", systemImage: "ellipsis")
                            }
                        }
                    }
                }
                .containerBackground(.clear, for: .navigation)
                .ownBarItems([], menu: ("更多", "ellipsis")) { moreItems }
        }
    }

    private var page: some View {
        VStack(spacing: 14) {
            // JuanGo: ✕, a segmented progress track and a ··· menu; the question type and level pips underneath.
            VStack(spacing: ownBar ? 6 : 14) {
                // 和左右兩顆圓鈕同一排（跟安卓一樣），省下一整排給題目
                progressTrack
                    .padding(.horizontal, ownBar ? 60 : 0)
                    .frame(height: ownBar ? 52 : 14)
                HStack(alignment: .firstTextBaseline) {
                    Text(engine.current?.type.rawValue ?? title).font(.app(.title3, .bold))
                    Spacer()
                    if let w = engine.current?.word {
                        HStack(spacing: 4) {
                            ForEach(1...5, id: \.self) { i in
                                Circle().fill(i <= w.srsLevel ? Color.themeAccent : Color.secondary.opacity(0.22)).frame(width: 7, height: 7)
                            }
                        }
                        Text(levelNames[max(0, min(5, w.srsLevel))]).font(.app(.caption, .bold)).foregroundStyle(.textSecondary)
                    }
                }
            }
            .padding(.top, ownBar ? 0 : 8)
            if let item = engine.current {
                Group {
                    switch item.type {
                    case .flashcard:
                        FlashcardQuestion(word: item.word, canUndo: engine.canUndo, onUndo: { engine.undo(ctx: ctx) },
                                          onDetail: { detail = item.word }, onGrade: { grade($0) })
                    case .spelling, .listenSpell:
                        SpellingQuestion(word: item.word, listen: item.type == .listenSpell, canUndo: engine.canUndo,
                                         onUndo: { engine.undo(ctx: ctx) }, onGrade: { grade($0, $1) })
                    default:
                        ChoiceQuestion(word: item.word, type: item.type, ownWords: { engine.ownWords(ctx) }, canUndo: engine.canUndo,
                                       onUndo: { engine.undo(ctx: ctx) }, onGrade: { grade($0, $1) })
                    }
                }
                .id(item.id)
                .transition(.opacity)   // each question slides its own parts in (StaggerIn)
            }
        }
        .padding(.horizontal, 18)
        .animation(.spring(duration: 0.35), value: engine.pos)
        // the card on screen first, then the next few, so their example sentences are ready when they come up
        .onChange(of: engine.pos, initial: true) { _, p in
            ExampleStore.shared.prepare(engine.queue.dropFirst(p).prefix(4).map(\.word))
        }
        .sensoryFeedback(.impact(weight: .light), trigger: gradeTick) { _, _ in settings.haptics }
        .onAppear { if !settings.studyRulesSeen { showRules = true; settings.studyRulesSeen = true } }
        .sheet(isPresented: $showRules) { RulesSheet() }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(item: $detail) { WordDetailSheet(word: $0).environment(\.wordWillDelete) { engine.drop($0) } }
        .appAlert("是否暫停休息？", isPresented: $confirmExit) {
            Button("繼續練") {}
            Button("離開", role: .cancel) { onClose() }
        } message: {
            Text(engine.endless ? "已完成 \(engine.answered) 題，已作答的單字均已記錄。" : "已完成的進度會保留，未測驗的單字下次再練習。")
        }
    }

    @ViewBuilder private var progressTrack: some View {
        if engine.endless {
            HStack(spacing: 8) {
                LIcon("infinity", size: 18, play: engine.answered > 0).fontWeight(.semibold).foregroundStyle(Color.themeAccent)
                Text(engine.progressText).font(.app(.subheadline, .semibold).monospacedDigit()).foregroundStyle(.textSecondary)
            }
            .frame(maxWidth: .infinity)
        } else {
            // One segment per word for a short round; a long one (a whole list of hundreds of words) gets a plain
            // bar instead, because a segment and a 3 pt gap per word pushed the track wider than the screen.
            Group {
                if engine.total <= 30 {
                    HStack(spacing: 3) {
                        ForEach(0..<max(1, engine.total), id: \.self) { i in
                            Capsule().fill(i < engine.done.count ? Color.themeAccent : Color.secondary.opacity(0.18))
                        }
                    }
                } else {
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.secondary.opacity(0.18))
                            Capsule().fill(Color.themeAccent)
                                .frame(width: g.size.width * CGFloat(engine.done.count) / CGFloat(max(1, engine.total)))
                        }
                    }
                }
            }
            .frame(height: 6)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .trailing) {
                Text(engine.progressText).font(.app(.caption2, .bold).monospacedDigit()).foregroundStyle(.textSecondary).offset(y: 14)
            }
            .animation(.spring(duration: 0.4), value: engine.done.count)
        }
    }

    private func grade(_ g: Grade, _ answer: String? = nil) {
        // typed and multiple-choice questions give their own right/wrong feedback the moment they're answered
        if engine.current?.type == .flashcard { gradeTick += 1 }
        engine.grade(g, answer: answer, ctx: ctx)
    }
}

struct RulesSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("ownBar") private var ownBar = true
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SectionBox(header: "使用提示") {
                        VStack(alignment: .leading, spacing: 0) {
                            rule("checkmark.circle", "右滑：會", "將於下次到期時再出現。")
                            Divider()
                            rule("xmark.circle", "左滑：不會", "約 20 分鐘後再出現，本輪亦會再次測驗。")
                            Divider()
                            rule("questionmark.circle", "不確定", "明天再複習一次。")
                            Divider()
                            rule("hand.tap", "點選：查看解釋", "卡片將翻至解釋面。")
                            Divider()
                            rule("heart", "愛心：加入喜歡", "喜歡的單字會進入「喜歡」清單。")
                            Divider()
                            rule("arrow.uturn.backward", "復原", "復原上一個答案。")
                        }
                    }
                    SectionBox(header: "選擇題與拼字") {
                        VStack(alignment: .leading, spacing: 0) {
                            rule("questionmark.circle", "不知道", "直接查看答案，記為不會；結果較猜測更準確。")
                            Divider()
                            rule("lightbulb", "提示", "拼字時補上下一個字母。使用提示後答對，記為不確定。")
                            Divider()
                            rule("tortoise", "慢速再聽", "聽力題以較慢速度再次朗讀。")
                            Divider()
                            rule("exclamationmark.circle", "差一點", "拼錯一個字母記為不確定，而非不會。")
                            Divider()
                            rule("keyboard", "再打一次", "拼錯後請依正確拼法輸入一次，成績仍以第一次為準。")
                        }
                    }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
            }
            .themedBackground()
            .navigationTitle("學習規則").navigationBarTitleDisplayMode(.inline)
            .ownBarItems([OwnBarButton(title: "完成", icon: "checkmark") { dismiss() }], back: false)
            .toolbar { if !ownBar { ToolbarItem(placement: .confirmationAction) { Button(role: .confirm) { dismiss() } } } }
        }
        .presentationDetents([.medium, .large]).calmSheet()
    }
    private func rule(_ icon: String, _ title: String, _ sub: String) -> some View {
        Label { VStack(alignment: .leading) { Text(title).font(.app(.headline)); Text(sub).font(.app(.caption)).foregroundStyle(.textSecondary) } }
            icon: { LIcon(icon).foregroundStyle(Color.themeAccent) }
            .frame(maxWidth: .infinity, alignment: .leading)
            .sectionRow()
    }
}

/// 不會 / 不確定 / 會 as three square tiles with an icon over the label.
struct GradeButtons: View {
    var onGrade: (Grade) -> Void
    /// One bar in the theme's colour, not three traffic lights: only 會 is filled.
    var body: some View {
        HStack(spacing: 4) {
            segment("不會", "xmark", .again)
            segment("不確定", "questionmark", .unsure)
            segment("會", "checkmark", .good, filled: true)
        }
        .padding(4)
        .outlinedHardShadow()
    }
    private func segment(_ t: String, _ icon: String, _ g: Grade, filled: Bool = false) -> some View {
        Button { onGrade(g) } label: {
            HStack(spacing: 6) {
                LIcon(icon).font(.app(.subheadline, .bold))
                Text(t).font(.app(.headline)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(filled ? Color.onAccent : Color.themeAccent)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(filled ? Color.themeAccent : .clear, in: .rect(cornerRadius: Radius.section - 4))
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
    }
}
