# 字庫戰爭：線上新增裝備／投資環境／投資策略

不用改 App、不用發版。內建的照舊；更新包的 `content` 欄位多放的，會出現在商店、補給、獎勵箱、選擇頁。

## 做法
1. 複製 `content_sample.json` 改成自己的內容（格式見 `WordWarBalance.swift` 底部 `WWContent` 的註解）。
2. `python3 make_update.py 版本號 wordwar_update.json 你的內容檔.json`
3. `python3 upload_update.py ...`（照原本的上傳流程，會傳到 CloudKit 公開資料庫。請自己確認後再傳）。
4. App 下次下載更新後，新內容就進遊戲。

## 欄位（鍵都可省略）
- **items 裝備**：`id`（英數底線、不可和內建重複）、`name`（≤12 字）、`symbol`（SF Symbol）、`price`、`text`（說明，省略會自動產生）；
  `atk` `hp` `spd`（0.2＝+20%，可為負）、`crit` `combo`（直接加機率）、`shield`（固定護盾，同護符的 100）、`stackAtk` `stackHit`（疊層）、
  `badges`（`"v" "n" "a" "d"` 羈絆）、`stageGold`（每過一關金幣）、`refreshOff`（刷新費減少）。
- **strategies 投資環境**：`id`、`title`；`shift`（難度）、`goldCap`（利息上限）、`upgradeOff`（升級費折扣 0～0.9）、`stageGold`、`level`（商店等級）、`gold`（開局金幣）、`health`（生命倍率）、`noFine`。
- **tactics 投資策略**：`id`、`text`（`{at}` 會換成節點編號）；立即：`gold` `level` `heal`（生命比例）`crates`（隨機裝備數）；
  指定節點：`grant`（裝備 id，`grantAt` 格後發，預設 1）或 `atk`（全隊攻擊加成，`atkAt` 格後的戰鬥，預設 2）。

## 安全
- 內容不合格（重複 id、數值離譜、grant 找不到裝備）→ 整包不使用，繼續用內建。
- 舊存檔裡的新增 id：更新包下架後，讀檔時自動拿掉，不會閃退；沒網路／沒下載就只有內建。
- 新增內容只能組合現有數值；要全新機制（新的戰鬥規則）仍需發版。
- `sh check.sh` 會用範例內容跑 300 局亂打並驗證存檔往返。
