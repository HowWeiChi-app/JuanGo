# 捲字 JuanGo 設計規則

iPhone（SwiftUI）和 Android（Flutter）用同一套版面。做新畫面時，先找 App 裡最接近的一頁，照它的版面和元件做。

## 顏色

- 只有一個強調色：使用者選的主題色（`Color.themeAccent`）。不用 `Color.accentColor`，在 `fullScreenCover` 裡它不會跟著主題。
- 所有按鈕，包含返回和關閉，都用主題色。
- 共 7 組主題，預設是鳳凰紅 `#A3162E`，定義在 `Core.swift` 的 `AppTheme.all`。頁面底色是主題的淡色，卡片（`Color.cardFill`）再深一階。
- 淺色和深色模式都要看過。

## 墨線硬陰影

- 卡片、按鈕和輸入框的共同樣式：不透明底色、1.5 pt 墨線外框、往右 1.5 pt 往下 2 pt 的實心陰影，陰影不模糊。
- 顏色用 `Color.inkOutline`、`Color.inkShadow`，深色模式會自動變柔和。
- 按下時往陰影的方向下沉，陰影收起。

| 用途 | iPhone | Android |
|---|---|---|
| 區塊卡片（可帶標題和腳註） | `SectionBox` | `Sec` |
| 任意形狀加上外框和陰影 | `outlinedHardShadow` | `InkBox`、`InkDecor` |
| 膠囊按鈕 | `PillButtonStyle` | `PillButton` |
| 自訂外型的按鈕 | `OutlinedCardButtonStyle` | `InkPress` |
| 分段選擇 | `OutlinedSegmentedPicker` | `Segmented` |
| 選單 | `AppMenuPicker` | `MenuBtn` |
| 搜尋框 | `SearchRow`，放在清單第一列，跟著頁面捲動 | `SearchBox` |
| 提示視窗 | `appAlert` | `showAlert` |

## 圓角

用 `Radius`：`sm` 8（小元件）、`md` 11、`section` 26（卡片）。高度 56 pt 以下的按鈕是膠囊，更高的用 26。

## 文字與圖示

- 所有控制項都用使用者選的 App 字體（`.app(…)`）。修版面時不換成系統字體，要找真正的原因。
- 系統字級放大有上限：iPhone 到 xxxLarge，Android 到 1.3 倍。改完版面要用最大字級檢查，不能擠壞或被切掉。
- iPhone 圖示用 SF Symbols（`LIcon`）。Android 用對應的 Cupertino Icons，沒有的再用 Material Icons（`sf_icons.dart`）。

## 版面與操作

- 只做直向。
- 點擊範圍至少 44 pt。
- 每一頁都套 `themedBackground`，底色、標題和返回鈕由它處理。
- 圖示按鈕要有 VoiceOver 說明；開啟「減少動態效果」時不放大動作。

## 兩個平台刻意不同的地方

- Android 的分頁列是平的底部列。
- Android 的選單從按鈕下方展開，不回彈。
- Siri 捷徑、Apple Intelligence 這類 Apple 專屬功能只有 iPhone 有。
