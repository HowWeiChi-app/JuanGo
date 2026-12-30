#!/bin/bash
# 建「片語收集」並裝到手機（me.howweichi.phraselab，和捲字分開）。用法：bash tools/phrase-lab/裝到手機.sh
set -euo pipefail
UDID="${1:-00008140-0010351008E3C01C}"; MODEL="${MODEL:-HWC-Chunker-v8a-c10.mlpackage}"
cd "$(dirname "$0")"; mkdir -p Model
rsync -a --delete "../../dist/phrase-model/$MODEL/" Model/PhraseModel.mlpackage/
xcodegen -q
DD="$HOME/Library/Developer/Xcode/DerivedData/PhraseLab-Install"; log="$(mktemp)"
xcodebuild -project PhraseLab.xcodeproj -scheme PhraseLab -configuration Release -destination 'generic/platform=iOS' -derivedDataPath "$DD" -allowProvisioningUpdates build >"$log" 2>&1 || { grep -E "error:" "$log" | sort -u || tail -20 "$log"; exit 1; }
echo "BUILD SUCCEEDED"
xcrun devicectl device install app --device "$UDID" "$DD/Build/Products/Release-iphoneos/PhraseLab.app" 2>&1 | grep -iE "installed|error"
