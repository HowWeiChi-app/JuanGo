#!/bin/bash
# 通宵訓練：等接上電才開始，依序跑多組實驗，每組各自存模型和紀錄，快到期限就不再開新的。
#   nohup caffeinate -ims bash tools/phrase-model/overnight.sh > dist/phrase-model/overnight/run.log 2>&1 &
# 期限預設「明天 14:00」，可用 DEADLINE=<epoch秒> 覆寫。結果彙整在 dist/phrase-model/overnight/summary.txt
cd "$(dirname "$0")/../.."
PY=dist/phrase-model/venv-nn/bin/python; OUT=dist/phrase-model/overnight; mkdir -p $OUT
DEADLINE="${DEADLINE:-$(date -v+1d -v14H -v0M -v0S +%s)}"
until pmset -g batt | grep -q "AC Power"; do sleep 30; done
echo "$(date '+%m/%d %H:%M') 開始（接上電），期限 $(date -r $DEADLINE '+%m/%d %H:%M')" | tee -a $OUT/summary.txt
MINI=sentence-transformers/all-MiniLM-L6-v2; DIST=distilbert-base-cased
run() {   # run <tag> <預估秒數> <train_bert 參數...>
  tag=$1; est=$2; shift 2
  if [ $(( $(date +%s) + est )) -gt "$DEADLINE" ]; then echo "$(date '+%H:%M') 略過 $tag（來不及在期限前跑完）" | tee -a $OUT/summary.txt; return; fi
  echo "$(date '+%H:%M') 開始 $tag" | tee -a $OUT/summary.txt
  $PY -I tools/phrase-model/train_bert.py tag=$tag human=1 exact=1 "$@" > $OUT/$tag.log 2>&1
  { echo "== $tag（$(date '+%H:%M') 完成）"; grep -E '最佳門檻|^ *0\.[0-9]+ +[0-9]+%|內建清單沒有|你標的一般|精準率 [0-9]+%（標出' $OUT/$tag.log | cut -c1-150; echo; } | tee -a $OUT/summary.txt
}
run minilm_news     4800  base=$MINI epochs=3
run distil_news    15000  base=$DIST epochs=3
run minilm_raw      5400  base=$MINI epochs=3 news_filter=0
run minilm_e6       9600  base=$MINI epochs=6 seed=8
run minilm_seed9    4800  base=$MINI epochs=3 seed=9
run distil_e5      25000  base=$DIST epochs=5
echo "$(date '+%m/%d %H:%M') 全部結束" | tee -a $OUT/summary.txt
