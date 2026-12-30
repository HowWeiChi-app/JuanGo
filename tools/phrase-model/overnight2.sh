#!/bin/bash
# 通宵第二版：先等已在跑的 minilm_news 做完，再依資料到位的情況跑實驗（大量新聞標好就優先跑）。
#   DEADLINE 預設明天 14:00。結果：dist/phrase-model/overnight/summary.txt
cd "$(dirname "$0")/../.."
PY=dist/phrase-model/venv-nn/bin/python; OUT=dist/phrase-model/overnight; D=dist/phrase-model
DEADLINE="${DEADLINE:-$(date -v+1d -v14H -v0M -v0S +%s)}"
MINI=sentence-transformers/all-MiniLM-L6-v2; DIST=distilbert-base-cased
nsent() { $PY -I - <<'PY'
import json,glob
s=set()
for f in glob.glob("dist/phrase-model/haiku_discover[2-9].json"): s.update(json.load(open(f)))
print(len(s))
PY
}
summ() { { echo "== $1（$(date '+%H:%M') 完成）"; grep -E '最佳門檻|^ *0\.[0-9]+ +[0-9]+%|內建清單沒有|你標的一般|精準率 [0-9]+%（標出' $OUT/$1.log | cut -c1-150; echo; } | tee -a $OUT/summary.txt; }
run() {   # run <tag> <model> <epochs> [其他參數...]
  tag=$1; model=$2; ep=$3; shift 3
  rate=0.030; [ "$model" = "$DIST" ] && rate=0.095
  est=$(( $(nsent) * ep * $(echo "$rate*1000/1" | bc) / 1000 + 600 ))
  if [ $(( $(date +%s) + est )) -gt "$DEADLINE" ]; then echo "$(date '+%H:%M') 略過 $tag（預估 ${est}s 來不及）" | tee -a $OUT/summary.txt; return 1; fi
  echo "$(date '+%H:%M') 開始 $tag（預估 ${est}s，$(nsent) 句）" | tee -a $OUT/summary.txt
  $PY -I tools/phrase-model/train_bert.py base=$model epochs=$ep tag=$tag human=1 exact=1 "$@" > $OUT/$tag.log 2>&1; summ $tag
}
# 1. 等 overnight 已在跑的 minilm_news（舊執行器被換掉，訓練本身沒中斷）
while pgrep -f "tag=minilm_news" > /dev/null; do sleep 30; done
grep -q '== minilm_news' $OUT/summary.txt || summ minilm_news
# 2. 資料到位就先跑大量新聞；還沒到就先跑補位實驗
fill=(minilm_raw minilm_seed9); big=0
while [ $(date +%s) -lt $DEADLINE ]; do
  until pmset -g batt | grep -q "AC Power"; do sleep 30; done
  if [ $big -eq 0 ] && [ -f $D/haiku_discover5.json ]; then
    run minilm_big $MINI 2 && big=1; [ $big -eq 0 ] && big=2
    run distil_big $DIST 1 ; continue
  fi
  if [ ${#fill[@]} -gt 0 ] && { [ $big -ne 0 ] || [ ! -f $D/haiku_discover5_batch.json ]; } ; then :; fi
  case "${fill[0]:-}" in
    minilm_raw)   fill=("${fill[@]:1}"); run minilm_raw $MINI 3 news_filter=0 ;;
    minilm_seed9) fill=("${fill[@]:1}"); run minilm_seed9 $MINI 3 seed=9 ;;
    *) [ $big -ne 0 ] && break; sleep 120 ;;
  esac
done
echo "$(date '+%m/%d %H:%M') 全部結束" | tee -a $OUT/summary.txt
