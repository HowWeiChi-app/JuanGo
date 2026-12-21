#!/bin/bash
# 等 Opus 5 小時額度重置後，自動接著標剩下的訓練句子（已標的會接續）
cd "$(dirname "$0")/../.."
sleep "$1"
for i in 0 1 2; do python3 -I tools/phrase-model/label_agy.py model="Claude Opus 5.5 (High)" src=train-sentences-agy.json ids=dist/phrase-model/train-rest-ids.json "shard=$i/3" "out=agy-train-opus-$i.json" >> dist/phrase-model/agy-train-opus-$i.log 2>&1 & done
wait
