# 捲字 JuanGo

捲字 JuanGo 是英文單字複習 App，用間隔複習幫你把單字從「初見」練到「精通」。單字範圍從國小、國中、大考一路到多益、雅思、托福。支援 iPhone 和 Android 雙平台。

## 功能

iPhone 最新版本是 [1.0.0 測試版](https://testflight.apple.com/join/Wwah5fEA)（TestFlight），Android 版還在審核。這一版加入單字對戰、好友、課文書架和雲端 AI

- **主頁**：每日目標進度環、待複習數、連續天數，一鍵開始今日學習；「我的清單」每列顯示幾個字待複習，還有自動產生的「最近答錯」列表
- **例句**：內建字庫多數都附有離線的例句和中文翻譯，不喜歡的例句可以「換一句」
- **探索**：左右滑動的單字卡，點兩下收進「我的單字」
- **相似字詞**：字卡的例句下方列出約 3 個意思相近的字
- **程度測驗**：新手導覽的 18 題適應性測驗，推定第 1 到第 6 級
- **大考考古題**：113 到 115 學年度學測英文選擇題，可以整份作答或依題型練習，答錯的單字能一次加入「我的單字」
- **新增**：輸入英文或中文查字；貼上從記事本或聊天複製的單字清單；拍照掃描課本，或從相簿和檔案（txt／csv）匯入
- **AI 翻譯**：字典沒有的字會自動翻成繁體中文。可填任何 OpenAI 相容的 API，預設使用裝置上的 Apple Intelligence。關閉時用 Apple 翻譯
- **對照字與片語**：同拼字的兩個意思（例：record 紀錄／錄製）各自念出資料庫的讀音，加入單字時選一個；清單匯入或拍照遇到時請你選，不替你猜。搜尋片語（take off）會列出片語卡：成分角色、可分離形式（find it out）和例句，貼上的句子裡的片語會自動標出
- **對照字練習**：從主頁的練習區（自由練習與學習紀錄之間）進入；例句挖空選意思、聽音選意思，每次 10 題；資料存在本機，離線也能查
- **字庫外查字**：內建字庫沒有時，先看拼字是否只差一個字母，再交給 AI；AI 的結果標示「AI 生成・非內建字庫」
- **字庫**：我的單字、清單以及內建字庫：
    - 大考詞彙：基礎 2000、進階 4000、學測 6000+
    - 國中小 1200：教育部國中小基本字彙
    - 多益 TOEIC、雅思 IELTS、托福 TOEFL
- **練習**：翻卡片、英翻中、中翻英、克漏字、聽力、拼單字；自動安排或手動挑選題型、無盡模式
    - 片語照考試的方式出題
    - 選擇題可以按「不知道」直接看答案
    - 拼單字直接在字母格裡打字，「提示」會補下一個字母；拼錯可以「再打一次」照著正確拼法打一遍
    - 聽力題可以「慢速再聽」
    - 結算頁先列出這輪的字，點字可看單字頁，也可以「只練答錯的字」
    - 複習以「天」為單位到期：昨晚練的字，今天早上就會出現在待複習
- **回報單字問題**：單字頁的選單按「回報問題」，可以回報解釋、音標、詞性、例句、發音或分級錯誤；沒網路時先存著，下次打開 App 再送出
- **考前倒數**：設定考試名稱和日期，主頁顯示倒數，並依剩下的天數調整每日新字
- **我的**：連續天數、學習日曆、熟練階梯、成就勳章
- **捲字 Pro 方案頁**：可以先看方案和價格（捲字 Pro、GOs PRO、180 天考前衝刺包），商店開通後才能購買
- **單字對戰**：登入並做完 18 題程度測驗後，和積分相近的玩家即時對戰
    - 一局 10 題、每題 10 秒，英翻中和中翻英各半；答對越快分數越高
    - 排位賽有六個段位和賽季排行，題目難度跟著雙方積分走；等太久會改配電腦
    - 免費版每天 10 場排位賽，捲字 Pro 不限；用房間代碼和朋友對戰不計分、不限場次
    - 完整規則見 `docs/單字對戰規則.md`
    - 首頁有賽季主題橫幅與考試倒數，主題和日期由伺服器決定，2026 年或主題未啟用時不顯示
- **好友**：用好友代碼、連結或 QR code 加好友，可以開公開房間，也能把對戰結果做成 Instagram 限動圖片
- **課文書架**：拍下課本或從相簿匯入，整篇課文變成可以點字查詢的電子書，依「書 › 課 › 頁」整理，登入後同步；免費版可以建 1 課（最多 3 頁）
- **雲端 AI（捲字 Pro）**：登入的 Pro 用戶可以用伺服器上的 AI，每月有使用次數上限，App 裡不放任何 AI 金鑰
- **App 捷徑**：對 Siri 說「用 JuanGo 開始今日學習」，或從 Spotlight、捷徑 App、動作按鈕直接開始今天的練習
- **每日提醒**：設定的時間提醒複習，並說今天有幾個字到期；當天已經練過就不提醒
- **備份與分享**：設定 › 備份可匯出／還原全部資料；清單頁右上角可把清單分享成檔案或 8 碼分享代碼，別人在「新增 › 匯入檔案／輸入分享代碼」加入
- **帳號與同步**：用 Email 連結登入（Supabase），單字和進度自動備份到雲端，換手機登入就回來
- 7 組主題色，頁面底色與區塊跟著主題色調變化，支援深色模式
- 支援 VoiceOver（圖示按鈕、圖表、日曆、勳章都有完整說明）、大字體和「減少動態效果」

Android 版有帳號與同步，用同一個 Email 登入後，iPhone 和 Android 的單字和進度會合併。Android 版也有單字對戰、好友、課文書架（用 Google ML Kit 辨識文字）和分享代碼；目前沒有拍照抓單字、「換一句」、Siri 捷徑和圓體字型，AI 功能用捲字 Pro 的雲端 AI。

## 設計

- iPhone 版以原生 SwiftUI 元件為主（List、Liquid Glass 按鈕），搜尋框是自製的玻璃膠囊，規則寫在 `docs/DESIGN.md`
- Android 版用 Flutter 照同一套版面製作
- iPhone 版的圖示使用 Apple 的 SF Symbols，Android 版使用 Material Icons

## 專案結構

完整的資料夾地圖、iOS 與 Android 依功能分類的檔案對照、兩邊必須一致的規則，寫在 [`docs/專案架構.md`](docs/專案架構.md)。

| 路徑 | 內容 |
|---|---|
| `ios/` | iPhone App（原生 SwiftUI），程式碼在 `ios/JuanGo/`。主頁在 `StudyTab.swift`，練習流程拆成 `StudyFlow`（設定）、`SessionEngine`（出題與排程）、`SessionView`、`Questions`（各題型）、`Summary`（結算、學習紀錄） |
| `android/` | Android App（Flutter），程式碼在 `android/lib/`、測試在 `android/test/`。內層的 `android/`（Gradle 外殼）和字典檔由 `tool/產生Android專案.sh` 產生，不進版本控制 |
| `ios/JuanGo/words.json` | 內建字典（10,492 個字，含分級、標記、例句和相似字詞），兩個平台共用 |
| `ios/JuanGo/exams.json` | 學測英文考古題，兩個平台共用 |
| `supabase/` | 雲端同步、單字對戰、好友、課文書架、訂閱和 AI 配額的資料表與權限規則；每個 SQL 檔的分類和執行順序寫在 [`supabase/README.md`](supabase/README.md) |
| `supabase/functions/` | Edge Functions：雲端 AI、可疑異動通知、社群活動；部署和測試見 `supabase/functions/README.md` |
| `tools/examples/` | 在 Mac 上用 Apple Intelligence 批次產生例句，產生後用 `合併例句.py` 併進 `words.json`。比對單字的 `WordMatch.swift` 和 App 裡是同一套規則，修改時兩邊要一起改 |
| `tools/exams/` | 把大考中心公布的試題和答案 PDF 轉成 `exams.json` |
| `tools/similar/` | 產生相似字詞，寫進 `words.json` |
| `tools/battle/` | 從 `words.json` 產生對戰題庫 `supabase/06_對戰題庫.sql` |
| `tools/發版.sh` | 編譯要發布的 APK 和 IPA |
| `tools/舊開發版更新檔.sh` | 把 Android 安裝檔放上 Supabase，給舊的 1.0.0 開發版抓更新（說明在 `docs/帳號與資料庫管理.md`） |
| `docs/` | 專案架構（`專案架構.md`）、介面設計規則（`DESIGN.md`）、單字對戰規則（`單字對戰規則.md`）、帳號與資料庫管理（`帳號與資料庫管理.md`）、iPhone 安裝教學（`iPhone安裝教學.md`） |
| `.github/workflows/` | 自動化流程：編譯 Android App、編譯 iPhone App |
| `release/` | 更新資訊 `latest.json`：已經安裝的 App 讀它檢查有沒有新版，`tools/發版.sh` 發版時重寫 |
| `dist/` | 本機的發版輸出，不進 repo；舊的截圖放在 `dist/archive/` |
| `截圖/`、`*.command` | 本機的實機截圖和開發用捷徑（自動對戰、裝到手機並上傳），不進 repo |

## 授權

程式碼以 [PolyForm Noncommercial License 1.0.0](https://polyformproject.org/licenses/noncommercial/1.0.0) 授權（全文見 `LICENSE`）：可以免費使用、修改和分享，但不能用在商業用途。下方列出的單字資料、字表和圖示，仍各自依原本的授權使用。

## 資料來源與授權

- 大考詞彙與分級：大學入學考試中心《高中英文參考詞彙表》（111 學年度起適用），僅供非營利學習使用。
- 國中小 1200：教育部《十二年國民基本教育課程綱要 語文領域－英語文》附錄五表一「基本 1,200 字」。
- 多益：[TOEIC Service List 1.2](https://newgeneralservicelist.com/toeic-service-list)（Browne, C. \& Culligan, B.），[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)；`words.json` 中由它而來的 `toeic` 標記同樣以 CC BY-SA 4.0 釋出。
- 雅思、托福字表，以及中文解釋與音標：整理自 [ECDICT](https://github.com/skywind3000/ECDICT)（MIT License），並轉為繁體中文（台灣用語），內容可能有誤。
- 圖示：Apple SF Symbols（iPhone）、Material Icons（Android，Apache 2.0）。
- 學習資料預設只存在自己的裝置上；登入帳號後會同步到 JuanGo 的 Supabase 專案（每個人只能讀寫自己的資料，分享清單只能用代碼取得，資料表與權限規則見 `supabase/01_基礎資料表.sql`）。打開 API 翻譯並設定 key 後，字典沒有的單字會傳到該 API 的伺服器翻譯；key 存在裝置的鑰匙圈，不在程式碼裡。

這是一個高中自主學習專案。
