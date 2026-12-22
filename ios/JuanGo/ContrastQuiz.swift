import SwiftUI

// MARK: - 對照字練習（同拼字兩個意思）
// 兩種題：「例句選意思」（例句挖空，選哪個意思）、「聽音選意思」（照資料庫的讀音念，選哪個意思）。
// 干擾項來自其他字的意思，題目和答案都來自 juango_senses。

struct ContrastQuizView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var appSettings
    @AppStorage("ownBar") private var ownBar = true

    struct Question: Identifiable {
        let id = UUID()
        let term: String
        let sense: Sense
        /// true：聽音選意思；false：例句選意思（prompt 是挖空的例句）
        let listen: Bool
        let blanked: String
        let options: [String]
    }

    @State private var questions: [Question] = []
    @State private var index = 0
    @State private var picked: String?
    @State private var score = 0
    @State private var loaded = false

    /// 練習的題目（最多 10 題）；沒有對照字時回傳空
    static func make(count: Int = 10) -> [Question] {
        let store = SenseStore.shared
        let everyMeaning = store.allWordSenses.map(\.meaningZh)
        var pool: [Question] = []
        for term in store.contrastTerms {
            let same = store.senses(for: term)
            let meanings = same.map(\.meaningZh)
            // 干擾項：其他字的意思，最多兩個
            let distractors = everyMeaning.filter { !meanings.contains($0) }.shuffled().prefix(2)
            for s in same {
                let options = (meanings + distractors).shuffled()
                pool.append(Question(term: term, sense: s, listen: true, blanked: term, options: options))
                if let e = s.exampleEn, let r = e.range(of: term, options: [.caseInsensitive]) {
                    let blanked = e.replacingCharacters(in: r, with: "＿＿＿")
                    pool.append(Question(term: term, sense: s, listen: false, blanked: blanked, options: options))
                }
            }
        }
        return Array(pool.shuffled().prefix(count))
    }

    var body: some View {
        NavigationStack {
            Group {
                if !loaded {
                    ProgressView()
                } else if questions.isEmpty {
                    ContentUnavailableNote(text: "目前沒有可練習的對照字。")
                } else if index >= questions.count {
                    resultView
                } else {
                    questionView(questions[index])
                }
            }
            .padding(22)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .themedBackground(title: "對照字練習")
            .navigationTitle("對照字練習")
            .navigationBarTitleDisplayMode(.inline)
            .ownLeadingButton(icon: "xmark", label: "關閉") { dismiss() }
            .toolbar { if !ownBar { ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } } } }
        }
        .presentationBackground { ZStack { appSettings.theme.background; PaperGrainView() } }
        .task {
            questions = Self.make()
            loaded = true
        }
    }

    @ViewBuilder private func questionView(_ q: Question) -> some View {
        VStack(spacing: 22) {
            Text("\(index + 1) / \(questions.count)").font(.app(.caption, .semibold)).foregroundStyle(.textSecondary)
            if q.listen {
                Text("聽音選意思").font(.app(.subheadline, .semibold)).foregroundStyle(.textSecondary)
                HStack(spacing: 14) {
                    Text(q.term).font(.app(size: 40, .semibold))
                    SpeakButton(text: q.term, ipa: q.sense.speechIPA)
                }
            } else {
                Text("選出句中「＿＿＿」的意思").font(.app(.subheadline, .semibold)).foregroundStyle(.textSecondary)
                Text(q.blanked).font(.app(.title3)).multilineTextAlignment(.center)
            }
            VStack(spacing: 10) {
                ForEach(q.options, id: \.self) { o in
                    Button { choose(o, for: q) } label: {
                        Text(o).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillButtonStyle(fill: optionFill(o, q), foreground: .primary))
                    .allowsHitTesting(picked == nil)   // 答完要看對錯的顏色，不用 disabled 變淡
                }
            }
            if picked != nil {
                Text(picked == q.sense.meaningZh ? "答對了" : "答案是「\(q.sense.meaningZh)」")
                    .font(.app(.subheadline, .semibold))
                Button(index + 1 == questions.count ? "看結果" : "下一題") {
                    picked = nil; index += 1
                }
                .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
            }
            Spacer(minLength: 0)
        }
    }

    private var resultView: some View {
        VStack(spacing: 16) {
            Text("答對 \(score) / \(questions.count)").font(.app(size: 34, .semibold))
            Button("再練一次") {
                questions = Self.make(); index = 0; score = 0; picked = nil
            }
            .buttonStyle(PillButtonStyle(fill: .themeAccent, foreground: .onAccent, glass: true))
        }
    }

    /// 答完才標色：正確答案綠色；自己選錯的那個不另外標
    private func optionFill(_ option: String, _ q: Question) -> Color? {
        guard picked != nil else { return nil }
        return option == q.sense.meaningZh ? Color.knowInk : nil
    }

    private func choose(_ option: String, for q: Question) {
        guard picked == nil else { return }
        picked = option
        if option == q.sense.meaningZh { score += 1 }
    }
}

/// 沒有內容時的說明文字（用系統字體以外的 App 字體）
private struct ContentUnavailableNote: View {
    let text: String
    var body: some View {
        Text(text).font(.app(.body)).foregroundStyle(.textSecondary).multilineTextAlignment(.center)
    }
}
