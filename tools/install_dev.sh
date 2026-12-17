#!/bin/bash
# 建最佳化（Release）版的「捲字 Dev」並裝到手機：bundle id、icon、名稱都是 Dev，不會蓋到正式版。
# 用法：bash tools/install_dev.sh [UDID]
set -euo pipefail
UDID="${1:-00008140-0010351008E3C01C}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# 和正式版分開的 DerivedData，名稱裡的 Dev 才不會殘留到正式建置
DD="$HOME/Library/Developer/Xcode/DerivedData/JuanGo-DevInstall"
ID=me.howweichi.juango.dev
cd "$ROOT/ios"
log="$(mktemp)"
status=0
xcodebuild -project JuanGo.xcodeproj -scheme JuanGo -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath "$DD" -allowProvisioningUpdates \
  PRODUCT_BUNDLE_IDENTIFIER=$ID ASSETCATALOG_COMPILER_APPICON_NAME=AppIconDev \
  JUANGO_DEV=YES ENABLE_USER_SCRIPT_SANDBOXING=NO build >"$log" 2>&1 || status=$?
git checkout -- JuanGo/InfoPlist.xcstrings
if [ $status -ne 0 ]; then grep -E "error:|BUILD FAILED" "$log" || tail -20 "$log"; exit $status; fi
echo "BUILD SUCCEEDED"
APP="$DD/Build/Products/Release-iphoneos/JuanGo.app"
name="$(plutil -extract CFBundleDisplayName raw "$APP/zh-Hant.lproj/InfoPlist.strings" 2>/dev/null || true)"
case "$name" in *Dev) echo "名稱：$name";; *) echo "名稱不是 Dev（$name），不安裝"; exit 1;; esac
[ "$(plutil -extract CFBundleIdentifier raw "$APP/Info.plist")" = "$ID" ] || { echo "bundle id 不對，不安裝"; exit 1; }
for i in $(seq 1 12); do
  if xcrun devicectl device install app --device "$UDID" "$APP" 2>&1 | grep -q "App installed"; then
    echo installed
    xcrun devicectl device process launch --terminate-existing --device "$UDID" $ID 2>&1 | grep -iE "launched|error" || true
    exit 0
  fi
  sleep 5
done
echo "手機連不上，沒有安裝（已建好，解鎖後重跑這支即可）"; exit 2
