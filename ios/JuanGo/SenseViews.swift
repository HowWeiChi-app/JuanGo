import SwiftUI

// MARK: - 對照字與片語的畫面（搜尋結果用）

/// 片語卡：類型、成分角色、可分離提示、意思與例句
struct PhraseCard: View {
    let phrase: PhraseEntry
    var matched: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(phrase.phrase).font(.app(.title3, .bold))
                SpeakButton(text: phrase.phrase)
                Spacer()
                Text(phrase.typeLabel).font(.app(.caption, .semibold)).foregroundStyle(.textSecondary)
            }
            if let matched, matched.lowercased() != phrase.phrase.lowercased() {
                Text("句中使用的是「\(matched)」").font(.app(.footnote)).foregroundStyle(.textSecondary)
            }
            if let comps = phrase.components, !comps.isEmpty {
                HStack(spacing: 8) {
                    ForEach(Array(comps.enumerated()), id: \.offset) { _, c in
                        VStack(spacing: 2) {
                            Text(c.text).font(.app(.subheadline, .semibold))
                            Text(Self.roleLabel(c.role)).font(.app(.caption2)).foregroundStyle(.textSecondary)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Capsule().fill(Color.primary.opacity(0.08)))   // 卡片本身已是 cardFill 區塊，膠囊要深一階才看得出來
                    }
                }
            }
            if phrase.separable == true {
                let ex = phrase.separatedExample.map { "，例如 \($0)" } ?? ""
                Label("可分離：代名詞須置於中間\(ex)", systemImage: "arrow.left.and.right")
                    .font(.app(.footnote)).foregroundStyle(Color.themeAccent)
            }
            ForEach(phrase.senses ?? []) { s in
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.meaningZh).font(.app(.subheadline, .semibold))
                    if let e = s.exampleEn, !e.isEmpty { Text(e).font(.app(.footnote)).foregroundStyle(.textSecondary) }
                }
            }
            if let note = phrase.noteZh, !note.isEmpty {
                Text(note).font(.app(.footnote)).foregroundStyle(.textSecondary)
            }
        }
        .padding(.vertical, 4)
    }

    static func roleLabel(_ role: String) -> String {
        switch role {
        case "verb": return "動詞"
        case "particle": return "介副詞"
        case "preposition": return "介系詞"
        case "noun": return "名詞"
        case "adjective": return "形容詞"
        case "adverb": return "副詞"
        case "conjunction": return "連接詞"
        case "pair": return "成對"
        default: return role
        }
    }
}

/// 對照字的兩個（或更多）意思，每個都有自己的讀音與加入按鈕
struct ContrastCard: View {
    let term: String
    let senses: [Sense]
    var onPick: (Sense) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(senses) { s in
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(term).font(.app(.headline))
                            if let p = s.pos, !p.isEmpty { Text(Self.posLabel(p)).font(.app(.caption, .semibold)).foregroundStyle(Color.themeAccent) }
                            if let c = s.contrastType { Text(c == "vowel" ? "母音不同" : "重音不同").font(.app(.caption)).foregroundStyle(.textSecondary) }
                        }
                        if let ipa = s.ipaUs, !ipa.isEmpty { Text(ipa).font(.app(.subheadline)).foregroundStyle(.textSecondary) }
                        Text(s.meaningZh).font(.app(.subheadline, .semibold))
                        if let e = s.exampleEn, !e.isEmpty { Text(e).font(.app(.footnote)).foregroundStyle(.textSecondary) }
                    }
                    Spacer(minLength: 8)
                    VStack(spacing: 10) {
                        SpeakButton(text: term, ipa: s.speechIPA)
                        Button { onPick(s) } label: { Text("加入").font(.app(.subheadline, .semibold)) }
                            .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.small)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    static func posLabel(_ p: String) -> String {
        switch p {
        case "noun": return "n."
        case "verb": return "v."
        case "adjective": return "adj."
        case "adverb": return "adv."
        default: return p
        }
    }
}

/// 要選意思的對照字：每個字列出它的意思，選定一個才能加入（不替使用者猜）
struct SenseChoiceSheet: View {
    @AppStorage("ownBar") private var ownBar = true
    let terms: [String]
    var onChoose: ([String: Sense]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: [String: Sense] = [:]

    var body: some View {
        NavigationStack {
            List {
                ForEach(terms, id: \.self) { term in
                    Section(term) {
                        ForEach(SenseStore.shared.senses(for: term)) { s in
                            Button { chosen[term] = s } label: {
                                HStack {
                                    if let p = s.pos, !p.isEmpty { Text(ContrastCard.posLabel(p)).font(.app(.caption, .semibold)).foregroundStyle(Color.themeAccent) }
                                    Text(s.meaningZh).foregroundStyle(.primary)
                                    Spacer()
                                    LIcon(chosen[term]?.senseId == s.senseId ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(chosen[term]?.senseId == s.senseId ? Color.themeAccent : .secondary)
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("選擇意思")
            .navigationBarTitleDisplayMode(.inline)
            .ownLeadingButton(icon: "xmark", label: "取消") { dismiss() }
            .ownBarItems(chosen.count == terms.count ? [OwnBarButton(title: "加入", icon: "checkmark", showsTitle: true) { onChoose(chosen); dismiss() }] : [], back: false)
            .toolbar {
                if !ownBar {
                    ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("加入") { onChoose(chosen); dismiss() }
                            .disabled(chosen.count != terms.count)
                    }
                }
            }
        }
    }
}

/// 點對照字的一個意思時，給「確認單字」用的條目（沿用內建字庫的等級，讀音去掉斜線）
extension Sense {
    func dictEntry(term: String) -> DictEntry {
        DictEntry(w: term.lowercased(), ipa: speechIPA ?? "", pos: ContrastCard.posLabel(pos ?? ""), zh: [meaningZh],
                  def: "", ex: exampleEn ?? "", exZh: exampleZh ?? "",
                  lv: Dictionary_.lookup(term)?.w.lowercased() == term.lowercased() ? (Dictionary_.lookup(term)?.lv ?? "—") : "—",
                  sense: senseId)
    }
}
