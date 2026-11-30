#!/usr/bin/env bash
# 建置並安裝 .demo 版到 iPhone，再用 maestro-runner 跑 demo.yaml（QuickTime 另外手動錄）。
# 用法：在 repo 根目錄執行  bash tools/demo/錄影.sh [install|run]   （不給參數就兩步都做）
# iPhone 要接上並解鎖，Xcode 要登入簽署用的 Apple 帳號。IPHONE_UDID 指定裝置。
set -euo pipefail
cd "$(dirname "$0")/../.."

BUNDLE=io.github.howweichi.juango.demo
STEP="${1:-all}"
TEAM="${DEVELOPMENT_TEAM:-$(awk -F'= ' '/DEVELOPMENT_TEAM/{gsub(";","",$2); print $2; exit}' ios/JuanGo.xcodeproj/project.pbxproj)}"
: "${IPHONE_UDID:?請設定 IPHONE_UDID（xcrun devicectl list devices）}"

if [ "$STEP" != run ]; then
  xcodebuild -project ios/JuanGo.xcodeproj -scheme JuanGo -configuration Debug \
    -destination "id=$IPHONE_UDID" -derivedDataPath ios/build/demo -allowProvisioningUpdates \
    DEVELOPMENT_TEAM="$TEAM" PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE" -quiet build
  xcrun devicectl device install app --device "$IPHONE_UDID" \
    ios/build/demo/Build/Products/Debug-iphoneos/JuanGo.app --quiet
fi
if [ "$STEP" != install ]; then
  "${MAESTRO_RUNNER:-$HOME/.maestro-runner/bin/maestro-runner}" --platform ios --device "$IPHONE_UDID" \
    --team-id "$TEAM" test --output ios/build/demo/report tools/demo/demo.yaml
fi
