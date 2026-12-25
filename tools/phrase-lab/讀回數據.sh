#!/bin/bash
# 把手機上「片語收集」的文章和標記讀回 dist/phrase-model/lab/<日期>/（私人資料，不進 git）
set -euo pipefail
UDID="${1:-00008140-0010351008E3C01C}"; OUT="$(cd "$(dirname "$0")/../.." && pwd)/dist/phrase-model/lab/$(date +%m%d-%H%M)"
mkdir -p "$OUT"
xcrun devicectl device copy from --device "$UDID" --domain-type appDataContainer --domain-identifier me.howweichi.phraselab --source Documents/articles --destination "$OUT/articles" 2>&1 >/dev/null || { echo "讀不到：手機連不上，或還沒有任何文章"; rmdir "$OUT"; exit 1; }
python3 - "$OUT/articles" <<'P'
import glob, json, sys
A = [json.load(open(f)) for f in glob.glob(sys.argv[1] + "/*.json")]
print(len(A), "篇，看完", sum(a["reviewed"] for a in A), "篇；標錯", sum(len(a["wrong"]) for a in A), "頭尾不準", sum(len(a["fixed"]) for a in A), "補上", sum(len(a["missed"]) for a in A))
P
echo "$OUT"
