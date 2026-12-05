#!/usr/bin/env bash
# 建置並安裝 .demo 版到 iPhone，再用 maestro-runner 跑 demo.yaml（QuickTime 另外手動錄）。
# 用法：在 repo 根目錄執行  bash tools/demo/錄影.sh [install|run]   （不給參數就兩步都做）
# iPhone 要接上並解鎖，Xcode 要登入簽署用的 Apple 帳號。IPHONE_UDID 指定裝置。
set -euo pipefail
cd "$(dirname "$0")/../.."

BUNDLE=io.github.howweichi.juango.demo
STEP="${1:-all}"
export MAESTRO_RUNNER_NO_TELEMETRY=1
# maestro-runner 裝到手機上的控制程式；個人開發帳號用不了它預設的 ID
export DEVICELAB_IOS_AGENT_BUNDLE_ID="${DEVICELAB_IOS_AGENT_BUNDLE_ID:-io.github.howweichi.juango.agent}"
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
