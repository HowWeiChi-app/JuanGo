# 捲字 JuanGo

捲字 JuanGo 是英文單字複習 App，用間隔複習幫你把單字從「初見」練到「精通」。單字範圍從國小、國中、大考一路到多益、雅思、托福。iPhone 版用 SwiftUI 製作，Android 版用 Flutter 製作，兩邊版面相同。

## 功能

最新版本是 [0.2.0 測試版](https://github.com/HowWeiChi-app/JuanGo/releases/tag/v0.2.0)（build 11），這一版加入單字對戰、好友、課文書架和雲端 AI，App 也會自己檢查更新。

- **主頁**：每日目標進度環、待複習數、連續天數，一鍵開始今日學習；「我的清單」每列顯示幾個字待複習，點一下就練那個清單，還有自動產生的「最近答錯」列表；今天練完會顯示明天有幾個字要複習；自由練習、學習紀錄
- **例句**：內建字庫多數都附有事先產生的例句和中文翻譯，少數由裝置端 Apple Intelligence 在背景補上；例句裡的單字會標出來。單字頁和字卡背面可以聽整句例句，不喜歡的例句可以「換一句」
- **探索**：左右滑的單字卡，點兩下收進「我的單字」
- **相似字詞**：字卡的例句下方列出約 3 個意思相近的字
- **程度測驗**：新手導覽的 18 題適應性測驗，答對變難、答錯變簡單，推定第 1 到第 6 級
- **大考考古題**：113 到 115 學年度學測英文選擇題，可以整份作答或依題型練習，答錯的單字能一次加入「我的單字」
- **新增**：輸入英文或中文查字；貼上從記事本或聊天複製的單字清單；拍照掃描課本，或從相簿和檔案（txt／csv）匯入
- **AI 翻譯**：字典沒有的字會自動翻成繁體中文。可填任何 OpenAI 相容的 API，預設是 [Agnes AI](https://platform.agnes-ai.com) 的免費模型；沒有 key 時用裝置上的 Apple Intelligence。關閉時用 Apple 翻譯
- **字庫**：我的單字、清單以及內建字庫：
    - 大考詞彙：基礎 2000、進階 4000、學測 6000+
    - 國中小 1200：教育部國中小基本字彙
    - 多益 TOEIC、雅思 IELTS、托福 TOEFL
- **練習**：翻卡片、英翻中、中翻英、克漏字、聽力、拼單字；自動安排或手動挑選題型、無盡模式
    - 片語照考試的方式出題
    - 選擇題可以按「不知道」直接看答案
    - 拼單字直接在字母格裡打字，連字號、撇號這類符號會先給；「提示」會補下一個字母；英式、美式拼法都算對；拼錯可以「再打一次」照著正確拼法打一遍
    - 聽力題可以「慢速再聽」
    - 結算頁先列出這輪的字，點字可看單字頁，也可以「只練答錯的字」
    - 複習以「天」為單位到期：昨晚練的字，今天早上就會出現在待複習
- **回報單字問題**：單字頁的選單按「回報問題」，可以回報解釋、音標、詞性、例句、發音或分級錯誤；沒網路時先存著，下次打開 App 再送出
- **考前倒數**：設定考試名稱和日期，主頁顯示倒數，並依剩下的天數調整每日新字
- **我的**：連續天數、學習日曆、熟練階梯、成就勳章
- **捲字 Pro 方案頁**：可以先看方案和價格（捲字 Pro、GOs PRO、180 天大考衝刺包），商店開通後才能購買
- **單字對戰**：登入並做完 18 題程度測驗後，和積分相近的玩家即時對戰
    - 一局 10 題、每題 10 秒，英翻中和中翻英各半；答對越快分數越高
    - 排位賽有六個段位和賽季排行，題目難度跟著雙方積分走；等太久會改配電腦
    - 免費版每天 10 場排位賽，捲字 Pro 不限；用房間代碼和朋友對戰不計分、不限場次
    - 完整規則見 `docs/單字對戰規則.md`
- **好友**：用好友代碼、連結或 QR code 加好友，可以開公開房間，也能把對戰結果做成 Instagram 限動圖片
- **課文書架**：拍下課本或從相簿匯入，整篇課文變成可以點字查詢的電子書，依「書 › 課 › 頁」整理，登入後同步；免費版可以建 1 課（最多 3 頁）
- **雲端 AI（捲字 Pro）**：登入的 Pro 用戶可以用伺服器上的 AI，每月有使用次數上限，App 裡不放任何 AI 金鑰
- **App 捷徑**：對 Siri 說「用 JuanGo 開始今日學習」，或從 Spotlight、捷徑 App、動作按鈕直接開始今天的練習
- **每日提醒**：設定的時間提醒複習，並說今天有幾個字到期；當天已經練過就不提醒
- **備份與分享**：設定 › 備份可匯出／還原全部資料；清單頁右上角可把清單分享成檔案或 8 碼分享代碼，別人在「新增 › 匯入檔案／輸入分享代碼」加入
- **帳號與同步**：用 Email 連結登入（Supabase），單字和進度自動備份到雲端，換手機登入就回來
- **自己更新**：打開 App 會檢查 GitHub 上有沒有新版。iPhone 按「更新」就交給 SideInstaller 安裝，簽名剩 2 天以內會提醒「刷新簽名」，設定裡也看得到簽名到期日；Android 會提醒下載新版 APK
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

## 安裝

### iPhone

- **自己編譯**：用 Xcode 26 打開 `ios/JuanGo.xcodeproj`，在 Signing \& Capabilities 換成自己的 Team，執行到 iPhone 或模擬器。
- **自己簽名安裝 IPA**：下載 Releases 裡的 IPA，用 [Sideloadly](https://sideloadly.io) 或 [AltStore](https://altstore.io) 以自己的 Apple ID 簽名安裝。iPhone 要打開「設定 › 隱私權與安全性 › 開發者模式」，並在「設定 › 一般 › VPN 與裝置管理」信任自己的 Apple ID。免費 Apple ID 簽的 App 每 7 天要重簽一次（資料不會消失）。

需求：iOS 26、Xcode 26。

**用 SideInstaller 安裝（給第一次側載的人）：** 下面一步一步照著做就可以。

捲字還沒有上架 App Store，所以要用「側載」的方式安裝：用你自己的 Apple 帳號替 App 簽名，再裝到 iPhone 上。SideInstaller 是一個免費、開放原始碼的工具，可以直接在 iPhone 上完成這件事，大部分情況不需要電腦。

第一次大約要 20～30 分鐘。裝好之後，捲字會自己提醒更新和刷新簽名，按一下就好。

#### 先確認這幾件事

- **iPhone 的系統版本**：到「設定 › 一般 › 關於本機」看「iOS 版本」。捲字需要 **iOS 26 以上**。
  - iOS 27 以上：照下面的「A. iOS 27 以上（不用電腦）」做。
  - iOS 26：要先借用一台電腦做一次「配對檔」，照「B. iOS 26（要電腦一次）」做。
- **Wi-Fi**：第一次安裝要連 Wi-Fi。
- **Apple 帳號**：就是你登入 App Store 的帳號和密碼，免費帳號就可以。密碼只在你的手機上用來簽名，不會傳給捲字或 SideInstaller 的作者。
- **只從官方來源下載 SideInstaller**：官方網站是 [sideinstaller.net](https://sideinstaller.net/)，程式碼在 [GitHub](https://github.com/FrizzleM/SideInstaller)。**sideinstaller.com 是假網站**，可能會偷你的 Apple 帳號，不要用。

#### A. iOS 27 以上（不用電腦）

##### 第 1 步：從 App Store 下載兩個免費 App

| App | 用途 | 下載 |
| --- | --- | --- |
| Open Minis（1.16 以上） | 在手機上跑安裝 SideInstaller 的指令 | [App Store](https://apps.apple.com/app/id6759188481) |
| LocalDevVPN | 讓手機自己連到自己，安裝時要開著 | [App Store](https://apps.apple.com/app/id6755608044) |

##### 第 2 步：打開開發者模式和定位權限

1. 到「設定 › 隱私權與安全性 › 開發者模式」，把開關打開，手機會要求重新開機。
2. 到「設定 › App › Open Minis › 位置」，選「永遠」。這只是讓 Open Minis 在背景繼續跑，不會收集你的位置。

##### 第 3 步：在 Open Minis 安裝 SideInstaller

1. 在 iPhone 用 Safari 打開 [sideinstaller.net/install.html](https://sideinstaller.net/install.html)，看過並同意使用條款。
2. 打開 LocalDevVPN，按連線，讓它保持連線。
3. 打開 Open Minis，點右上角的終端機圖示，再點 **Shell Terminal**，會出現一個可以打字的畫面（終端機）。
4. 貼上這一行，按鍵盤上的「換行」執行：

   ```sh
   wget -qO- https://raw.githubusercontent.com/FrizzleM/siboot/main/minis/install.sh | sh
   ```

5. 照畫面上的說明做。手機會跳出一組配對碼，到「設定」出現的配對提示裡輸入；接著依序輸入你的 **Apple 帳號 email**、**密碼**，和手機或其他 Apple 裝置收到的 **6 位數驗證碼**。
6. 畫面說完成之前不要切走 Open Minis。
7. 到「設定 › 一般 › VPN 與裝置管理」，點你的 Apple 帳號，按「信任」。

##### 第 4 步：在 SideInstaller 登入

1. 確認 LocalDevVPN 還是連線中。
2. 打開 SideInstaller，登入你的 Apple 帳號。之後它會用這個帳號替捲字簽名。

##### 第 5 步：安裝捲字

1. 確認 LocalDevVPN 連線中。
2. 在 iPhone 用 Safari 打開這個連結：**[一鍵安裝捲字 JuanGo 0.2.0](https://sideinstaller.net/open.html?url=https%3A%2F%2Fgithub.com%2FHowWeiChi-app%2FJuanGo%2Freleases%2Fdownload%2Fv0.2.0%2FJuanGo-0.2.0.ipa)**
3. 網頁會顯示安裝檔來自 `github.com/HowWeiChi-app/JuanGo`，然後打開 SideInstaller。如果沒有自動打開，按網頁上的按鈕。
4. SideInstaller 問要不要安裝時按確定，等它下載、簽名、安裝完成，主畫面就會出現捲字。

#### B. iOS 26（要電腦一次）

iOS 26 的 iPhone 要先用電腦做一個「配對檔」，之後就可以在手機上完成。

1. **安裝 SideInstaller**：在 iPhone 用 Safari 打開 [sideinstaller.net/install.html](https://sideinstaller.net/install.html)，展開最下面的 **Legacy（Enterprise certificates）**：先安裝 DNS 描述檔，並在「設定 › 一般 › VPN 與裝置管理 › DNS」選 SideInstaller；再按其中一個憑證的 **Install**，到「設定 › 一般 › VPN 與裝置管理」信任它（打不開就換另一個）。裝好捲字之後，記得把 DNS 描述檔刪掉。
2. **在電腦做配對檔**：
   - 在 Mac 或 Windows 電腦下載 [idevice_pair](https://github.com/jkcoxson/idevice_pair/releases/latest)，用線把 iPhone 接上電腦，iPhone 問要不要信任這台電腦時按「信任」。
   - 在 idevice_pair 選你的 iPhone。iOS 26.4 以上選 **Remote pairing**，iOS 26.0～26.3 選 **Lockdown**。
   - 按 **Create**，完成前 iPhone 不要鎖定，再按 **Save to file…** 存檔。
3. 用 AirDrop、iCloud 雲碟或傳輸線把配對檔傳到 iPhone。
4. 從 App Store 安裝 [LocalDevVPN](https://apps.apple.com/app/id6755608044) 並連線。
5. 打開 SideInstaller，點 **Import pairing file**，選剛才的配對檔。
6. 接著做上面 A 的**第 4 步和第 5 步**。

#### 之後怎麼更新、刷新簽名

- **自動提醒**：0.2.0 build 11 以後的捲字，打開時會自己檢查 GitHub 上有沒有新版。有新版會跳出「有新版本」，按「更新」就會交給 SideInstaller 安裝，學習紀錄都會留著。
- **刷新簽名**：免費 Apple 帳號簽的 App 只能用 7 天。剩 2 天以內時，捲字會跳出「簽名快到期了」，按「刷新簽名」就會重新安裝一次，又能再用 7 天。也可以隨時到「我的」右上角的「設定 › 更新」看簽名到期日，按「刷新簽名」。
- 更新和刷新簽名時，LocalDevVPN 要連線中。
- **0.1.0 或 build 10 以前的版本**：這些版本還沒有自動更新，請再按一次上面的一鍵安裝連結，直接覆蓋安裝，學習紀錄都會留著；之後就會自己提醒。

#### 常見問題

- **App 打不開，說「不受信任的開發者」**：到「設定 › 一般 › VPN 與裝置管理」，點你的 Apple 帳號，按「信任」。
- **7 天後打不開**：簽名過期了。再按一次上面的一鍵安裝連結就好，學習紀錄不會消失。下次記得在到期前按捲字裡的「刷新簽名」。
- **說 App 數量已滿**：免費 Apple 帳號同時只能裝 3 個側載 App。可以刪掉不用的側載 App。
- **安裝卡住或失敗**：確認 LocalDevVPN 有連線、手機連著 Wi-Fi，再試一次。

這份教學也放在 [`docs/iPhone安裝教學.md`](docs/iPhone安裝教學.md)。

### Android

- **安裝 APK**：下載 Releases 裡的 APK，打開後依畫面提示允許安裝未知來源的 App。
- **自己編譯**：需要 Flutter 3.50、JDK 21 和 Android SDK 36。

```bash
cd android
bash tool/產生Android專案.sh
flutter test
flutter build apk --release
```

## 發版

1. 改版本號：`android/pubspec.yaml` 的 `version`（例如 `0.2.0+4`）、`android/lib/word_report.dart` 的 `appVersion` 和 `appBuild`，以及 `ios/JuanGo.xcodeproj` 的 `MARKETING_VERSION` 和 `CURRENT_PROJECT_VERSION`。兩個平台的版本要相同，`+` 後面的數字每版都要變大，手機才能直接更新，App 也是比這個數字判斷有沒有新版。
2. 在 repo 根目錄編譯，後面加上這版改了什麼（App 的更新提醒會顯示）。指令會跑檢查和測試，把 APK、IPA 放到 `dist/release/`，重寫 `release/latest.json`，最後印出 SHA-256。

   ```bash
   bash tools/發版.sh "這版改了什麼"
   ```

3. 到 GitHub Releases 建立 `v` 開頭的版本，附上這兩個檔案。測試版要勾選 Pre-release。
4. 安裝檔上傳好之後，再 commit 並推送 `release/latest.json`。已經安裝的 App 讀到它，才會提醒更新。

Android 版要用同一把簽名金鑰編譯，已安裝的手機才能直接更新，所以發版都在同一台電腦上做。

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

## Dia Cowork 修改紀錄

### DC-0C65C737（2026-11-25）整理檔案結構

只整理文件和本機輸出，沒有搬動或修改任何程式碼。

| 檔案 | 改了什麼 | 為什麼 |
|---|---|---|
| `docs/專案架構.md`（新增） | 資料夾地圖、iOS ↔ Android 依功能分類的檔案對照表、兩平台必須一致的規則、共用資料怎麼產生、測試在哪 | 兩個平台各 35～40 個檔案，改功能時要知道兩邊各改哪裡 |
| `supabase/README.md`（新增） | 21 個 SQL 檔依分類列出用途、完整執行順序與重跑規則、Edge Functions 對照 | 原本執行順序散在各檔開頭註解和 `docs/單字對戰規則.md` |
| `docs/單字對戰規則.md` | 移除不存在的 `supabase/check_bot_match.sql`，改成可直接貼上的一行檢查 SQL | 文件指向的檔案不存在 |
| `README.md` | 「專案結構」表連到上面兩份文件，補 `app/lib`、`app/test`、`supabase/functions/`、`截圖/`、`*.command` | 讓入口文件涵蓋所有資料夾 |
| `dist/`（本機，不進版控） | 舊截圖資料夾 `screenshots-*` 移到 `dist/archive/` | `tools/官網截圖.sh` 只用 `dist/screenshots/`，舊的混在一起不好找 |

驗證：逐檔確認 `ios/JuanGo/*.swift`、`app/lib/*.dart` 都在 `docs/專案架構.md`，`supabase/*.sql` 都在 `supabase/README.md`（缺漏 0）；`tools/`、`.github/` 沒有引用舊截圖資料夾。

### DC-AE767B8E（2026-11-25）把上次修改帶進正式資料夾

上一次（DC-0C65C737）的修改只留在 `捲字 JuanGo_tmp-2`，原資料夾沒有被覆蓋。這次把那些修改原樣搬進新的副本，讓「覆蓋原資料夾」可以一次套用。內容和上一節完全相同，沒有新的修改。

- 複製：`docs/專案架構.md`、`supabase/README.md`、`docs/單字對戰規則.md`、`README.md`（取自 `_tmp-2`）
- 搬移：`dist/screenshots-010-1617`、`dist/screenshots-main-partial-1539`、`dist/screenshots-old-20261119-1520` → `dist/archive/`
- 驗證：`diff -rq` 比對 `_tmp-2` 和這次的副本，除了本次的 PLAN.md／MEMORY.md／SUMMARY.md 與這一節之外沒有差異。

### DC-43C549C2（2026-11-25）清掉舊的工作副本

專案檔案沒有改。這次只刪了 `~/DiaWorkspace/` 裡兩份舊的 Dia Cowork 副本：

- `捲字 JuanGo_tmp-2`：上一次任務的副本，裡面的修改都已經在 `_tmp-3`（比對後只差紀錄檔）。
- `捲字 JuanGo_tmp`：11/24 調查 APK 大小用的副本（沒有改程式）。和現在的版本不同的檔案都是舊版，調查筆記已經記到 `MEMORY.md`。
- 保留：`捲字 JuanGo_tmp-3`（現在的副本）、`捲字 JuanGo 開發版_tmp*`（另一個專案）、`.backups`、`.history`。
- 驗證：`ls ~/DiaWorkspace` 已經沒有這兩個資料夾。第一次刪除時 Finder 剛好寫入 `.DS_Store`，所以重試了一次。

### DC-43C549C2（2026-11-25）正式資料夾整理：SQL 與腳本改中文檔名

直接在正式資料夾改（改之前完整備份在 `~/DiaWorkspace/.backups/改名前-20261125T104733`，追蹤中的檔案用 `git mv`）。資料夾名稱、Swift／Dart 程式檔、Xcode 專案、`supabase/functions/`、`.github/` 的檔名都沒改。

| 原檔名 | 新檔名 |
|---|---|
| `supabase/schema.sql` … `admin.sql`（20 個） | `supabase/01_基礎資料表.sql` … `20_資料庫整理.sql`，編號＝建議執行順序 |
| `supabase/battle_rules.json` | `supabase/對戰規則.json` |
| `tools/build_release.sh`、`deploy_dev.sh`、`release_dev.sh`、`release_link.sh`、`make_release_key.sh`、`capture_screens.sh` | `tools/發版.sh`、`裝到手機並上傳.sh`、`開發版發版.sh`、`舊開發版更新檔.sh`、`建立發版金鑰.sh`、`官網截圖.sh` |
| `tools/battle_autoplay.sh`、`battle_autoplay_android.sh` | `tools/自動對戰_iPhone.sh`、`自動對戰_Android.sh` |
| `tools/word_quota_test.sh`、`word_quota_cases.json` | `tools/單字上限測試.sh`、`單字上限案例.json` |
| `tools/battle_sim.py`、`write_latest.py` | `tools/對戰模擬.py`、`寫更新資訊.py` |
| `tools/battle/make_words.py`、`similar/merge.py`、`examples/merge.py`、`exams/parse.py` | `產生對戰題庫.py`、`合併相似字.py`、`合併例句.py`、`解析考古題.py` |
| `app/tool/prepare_android.sh` | `app/tool/產生Android專案.sh` |

所有引用舊檔名的地方（README、docs、SQL 註解、腳本內的路徑、`.command`、`.github/workflows/`、Swift／Dart 註解、Dart 測試讀的案例檔路徑）都換成新檔名。

驗證：整個專案 grep 舊檔名 0 筆；所有 `.sh`、`.command` 用 `bash -n` 檢查語法、`.py` 用 `py_compile` 都通過；`python3 tools/對戰模擬.py` 正常跑完（會核對 `07_排位賽.sql` 和 `對戰規則.json` 一致）；`sh tools/單字上限測試.sh` 14 個案例通過；`flutter test test/word_quota_test.dart test/textbook_test.dart` 24 個測試全部通過。

⚠️ 已經在 Supabase 執行過的 SQL 不受影響（資料庫不記檔名）；之後在 SQL Editor 找檔案改看編號。

### DC-43C549C2（2026-11-25）Android 資料夾改成和 iOS 並排

- `app/` 改名成 `android/`（`git mv`），讓根目錄變成 `ios/`、`android/` 並排。裡面的 `lib/`、`test/`、`assets/`、`tool/`、`pubspec.yaml` 是 Flutter 規定的名稱，沒改。內層的 `android/android/` 是 `tool/產生Android專案.sh` 自動產生的 Gradle 外殼，不進版控。
- 刪掉 IDE 自動產生的 `.idea/`、`juango.iml`（本來就不進版控）。
- 更新引用：`.github/workflows/build-app.yml`（觸發路徑、working-directory、APK 路徑）、`tools/` 裡的發版和安裝腳本（`cd android`、`android/pubspec.yaml`、APK 路徑）、README、`docs/專案架構.md`、Swift／Dart 註解。
- 驗證：整個專案找不到舊的 `app/` 路徑；`bash tool/產生Android專案.sh` 成功；`flutter test` 98 個測試全部通過；`flutter build apk --debug` 編譯成功。
- 備份：`~/DiaWorkspace/.backups/搬android前-20261125T110447`。
