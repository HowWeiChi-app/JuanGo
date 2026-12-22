#!/bin/bash
# 把「捲字 Dev」裝到別人的 iPhone 測閃退，並收集紀錄。Dev 版和正式版／TestFlight 版分開，不會動到對方資料。
# 對方手機：用線接上、解鎖、按「信任」，並打開「設定 › 隱私權與安全性 › 開發者模式」（打開後會重開機）。
# 用法：
#   bash tools/test_on_phone.sh            # 列出接著的手機
#   bash tools/test_on_phone.sh 裝 <UDID>   # 建置、註冊這支手機、安裝，然後開啟並即時記錄
#   bash tools/test_on_phone.sh 收 <UDID>   # 收：設定項目與翻譯步驟、捲字的閃退報告（裝之前就能先收 TestFlight 版的） → dist/phone-test/<時間>/
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ID=me.howweichi.juango.dev
DD="$HOME/Library/Developer/Xcode/DerivedData/JuanGo-PhoneTest"
MINE=00008140-0010351008E3C01C
cmd="${1:-}"; UDID="${2:-}"

if [ -z "$cmd" ]; then
  echo "接著的手機（不含你自己的 𝓒𝓨𝓨）："
  xcrun devicectl list devices 2>/dev/null | grep physical | grep -v "$MINE"
  echo; echo "下一步：bash tools/test_on_phone.sh 裝 <上面那串 UDID>"; exit 0
fi
[ -n "$UDID" ] || { echo "要給 UDID，先跑 bash tools/test_on_phone.sh 看"; exit 1; }
OUT="$ROOT/dist/phone-test/$(date +%m%d-%H%M)"

case "$cmd" in
裝)
  cd "$ROOT/ios"
  echo "建置中（第一次會把這支手機加進開發者帳號的裝置清單）…"
  log="$(mktemp)"
  # 測閃退用不到推播，Dev 的描述檔也沒有這個權限：用拿掉推播的權限檔簽
  ENT="$DD/phone-test.entitlements"; mkdir -p "$DD"; cp JuanGo.entitlements "$ENT"
  plutil -remove aps-environment "$ENT" 2>/dev/null || true
  xcodebuild -project JuanGo.xcodeproj -scheme JuanGo -configuration Release -destination "id=$UDID" \
    -derivedDataPath "$DD" -allowProvisioningUpdates \
    CODE_SIGN_ENTITLEMENTS="$ENT" PRODUCT_BUNDLE_IDENTIFIER=$ID ASSETCATALOG_COMPILER_APPICON_NAME=AppIconDev \
    JUANGO_DEV=YES ENABLE_USER_SCRIPT_SANDBOXING=NO build >"$log" 2>&1
  status=$?
  git checkout -- JuanGo/InfoPlist.xcstrings
  if [ $status -ne 0 ]; then grep -E "error:|BUILD FAILED" "$log" | head; echo "完整紀錄：$log"; exit $status; fi
  APP="$DD/Build/Products/Release-iphoneos/JuanGo.app"
  [ "$(plutil -extract CFBundleIdentifier raw "$APP/Info.plist")" = "$ID" ] || { echo "bundle id 不對，不安裝"; exit 1; }
  xcrun devicectl device install app --device "$UDID" "$APP" 2>&1 | grep -E "App installed|rror" || exit 1
  mkdir -p "$OUT"
  echo "已安裝「捲字 Dev」。手機上第一次開要到「設定 › 一般 › VPN 與裝置管理」信任開發者。"
  echo "現在開啟並即時記錄到 $OUT/console.txt（測完按 Ctrl-C，再跑「收」）"
  xcrun devicectl device process launch --console --terminate-existing --device "$UDID" -- $ID -crashTest YES 2>&1 | tee "$OUT/console.txt"
  ;;
收)
  mkdir -p "$OUT/crashes"
  if xcrun devicectl device copy from --device "$UDID" --domain-type appDataContainer --domain-identifier $ID \
    --source "Library/Application Support/devlog.txt" --destination "$OUT/devlog.txt" >/dev/null 2>&1; then
    echo "App 內紀錄：$OUT/devlog.txt"; grep -E "\[(settings|translate)\]" "$OUT/devlog.txt" | tail -20
  else echo "沒有 App 內紀錄（還沒裝 Dev 版或沒開過）"; fi
  # 只拿捲字自己的閃退報告（TestFlight 版的也在這裡），對方其他 App 的不碰
  xcrun devicectl device info files --device "$UDID" --domain-type systemCrashLogs --search JuanGo 2>/dev/null \
    | grep -oE "[^ ]*JuanGo[^ ]*\.ips" | sort -u | while read -r f; do
      xcrun devicectl device copy from --device "$UDID" --domain-type systemCrashLogs --source "$f" \
        --destination "$OUT/crashes/$(basename "$f")" </dev/null >/dev/null 2>&1 || echo "抓不到 $f"
    done
  echo "閃退報告：$(ls "$OUT/crashes" | wc -l | tr -d ' ') 份，在 $OUT/crashes"; ls "$OUT/crashes"
  ;;
*) echo "不認得「$cmd」：用 裝 或 收"; exit 1;;
esac
