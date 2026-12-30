# Android 版面模型：蒐集訓練資料

模型要判斷「課本這一行是標題、內文、生字、片語、頁碼還是雜訊」。訓練資料必須是 Android 上 ML Kit 的輸出（Mac 的 Vision 切行不一樣）。

1. 建 APK 時加 `--dart-define=OCR_DUMP=true`，裝到 Android 手機或 BlueStacks（不要解除安裝原本的 App，裡面有學習資料）。
2. 課文書架 → 匯入課本頁面，跟平常一樣。
3. 每頁會多一個 JSON 在 `/sdcard/Android/data/me.howweichi.juango/files/ocr-dump/`（只有文字和框，沒有照片）。
4. `adb pull` 到 `dist/layout-model/`（不進 git）。課本內容有著作權，照片和這些 JSON 都不要 commit。

標記和訓練的腳本等第一批資料到了，照實際的輸出寫。
