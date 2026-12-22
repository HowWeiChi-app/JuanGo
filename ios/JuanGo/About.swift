import SwiftUI

/// Settings › 關於與授權: where the word lists and exam questions come from, their licences, and privacy.
struct AboutView: View {
    private struct Source {
        let title: String
        let body: String
        let links: [(String, String)]
    }

    private static let contacts = [("認識 HowWeiChi", "https://howweichi.me/about/"), ("聯絡我們", "https://howweichi.me/contact/"),
                                   ("Instagram @howweichi.co", "https://www.instagram.com/howweichi.co")]
    private static let ceec = ("大考中心網站", "https://www.ceec.edu.tw")
    private static let sources: [Source] = [
        Source(title: "大考詞彙與分級",
               body: "大學入學考試中心《高中英文參考詞彙表》，僅供非營利學習使用。",
               links: [ceec]),
        Source(title: "學測英文考古題",
               body: "大學入學考試中心公布的 113 到 115 學年度學科能力測驗英文考科試題與參考答案，僅供學習使用。",
               links: [ceec]),
        Source(title: "國中小 1200",
               body: "教育部《十二年國民基本教育課程綱要 語文領域－英語文》附錄五表一「基本 1,200 字」。",
               links: []),
        Source(title: "多益",
               body: "TOEIC Service List 1.2，作者 Browne, C. 與 Culligan, B.，以 CC BY-SA 4.0 授權。捲字中源自該清單的多益標記同樣以 CC BY-SA 4.0 提供。",
               links: [("TOEIC Service List", "https://newgeneralservicelist.com/toeic-service-list"),
                       ("CC BY-SA 4.0", "https://creativecommons.org/licenses/by-sa/4.0/")]),
        Source(title: "雅思、托福、中文解釋與音標",
               body: "整理自 ECDICT（作者 skywind3000），MIT 授權，並轉換為繁體中文（台灣用語）。內容可能有誤，可於單字頁自行修改。",
               links: [("ECDICT", "https://github.com/skywind3000/ECDICT")]),
        Source(title: "圖示與插圖",
               body: "分頁圖示、插圖、段位與成就徽章，以及 QR code 樣式由 HowWeiChi 設計。其餘圖示為 Apple SF Symbols。",
               links: []),
        Source(title: "字型",
               body: "Apple 系統字型，包含 San Francisco、New York、Chalkboard SE，以及中文的蘋方、手札、宋體與圓體。",
               links: []),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SectionBox(header: "關於我們", footer: "本 App 由學生開發，並非任何學校的官方服務。") {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("HowWeiChi 是師大附中學生的自主學習專案，捲字 JuanGo 由我們設計與開發。")
                            .font(.app(.subheadline)).foregroundStyle(.primary)
                            .padding(.vertical, 8)
                        ForEach(Self.contacts, id: \.0) { title, url in
                            Divider()
                            Link(title, destination: URL(string: url)!)
                                .frame(maxWidth: .infinity, alignment: .leading).sectionRow()
                        }
                    }
                    .buttonStyle(.press).foregroundStyle(Color.themeAccent)
                }
                SectionBox {
                    Text("大考詞彙、分級與學測考古題永久免費，不受任何付費限制。捲字 Pro 係針對 App 功能收費，並非針對上述內容收費。")
                        .font(.app(.subheadline))
                        .padding(.vertical, 8)
                }
                SectionBox(header: "資料來源與授權") {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(Self.sources.enumerated()), id: \.element.title) { i, s in
                            if i > 0 { Divider() }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(s.title).font(.app(.subheadline, .semibold))
                                Text(s.body).font(.app(.footnote)).foregroundStyle(.textSecondary)
                                if !s.links.isEmpty {
                                    HStack(spacing: 16) {
                                        ForEach(s.links, id: \.0) { Link($0.0, destination: URL(string: $0.1)!) }
                                    }
                                    .buttonStyle(.press).foregroundStyle(Color.themeAccent)
                                    .font(.app(.footnote, .semibold))
                                    .padding(.top, 2)
                                }
                            }
                            .padding(.vertical, 8)
                        }
                    }
                }
                SectionBox(header: "隱私", footer: "資料儲存於此裝置，登入後同步至雲端。開啟雲端 AI 或使用自訂 API 時，字典未收錄的單字，以及錯因分析所需的練習紀錄，會傳送至 Claude AI 或該 API。") {
                    VStack(spacing: 0) {
                        Link("隱私權政策", destination: ProStore.privacyURL)
                            .frame(maxWidth: .infinity, alignment: .leading).sectionRow()
                        Divider()
                        Link("服務條款", destination: ProStore.termsURL)
                            .frame(maxWidth: .infinity, alignment: .leading).sectionRow()
                        Divider()
                        Link("GitHub 原始碼", destination: URL(string: "https://github.com/HowWeiChi-app/JuanGo")!)
                            .frame(maxWidth: .infinity, alignment: .leading).sectionRow()
                    }
                    .buttonStyle(.press).foregroundStyle(Color.themeAccent)
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 28).hingeCentered()
        }
        .themedBackground(title: "關於與授權")
        .navigationTitle("關於與授權")
    }
}
