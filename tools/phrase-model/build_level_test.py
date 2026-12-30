#!/usr/bin/env python3
"""分級測試題：從 words.json 的例句，每個等級抽一批，鎖住不拿來訓練。
每個字只取一句，抽樣固定（seed=21），結果寫到 dist/phrase-model/level-test.json（gitignored）。
  dist/phrase-model/venv-nn 不需要；直接用系統 python 即可。"""
import json, random
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
DIR = ROOT / "dist/phrase-model"
PER = {"1": 150, "2": 150, "3": 150, "4": 150, "5": 150, "6": 150, "雅思": 80, "托福": 80, "多益": 40, "國中小": 40}
rng = random.Random(21)
words = json.load(open(ROOT / "ios/JuanGo/words.json"))
by = {}
for w in words:
    if w.get("ex") and w.get("lv") in PER:
        by.setdefault(str(w["lv"]), []).append({"w": w["w"] if "w" in w else w.get("term", ""), "text": w["ex"]})
test, seen = [], set()
for lv, n in PER.items():
    pool = [x for x in by.get(lv, []) if x["text"] not in seen]
    rng.shuffle(pool)
    for x in pool[:n]:
        seen.add(x["text"]); test.append({"id": f"L{lv}-{len(test):04d}", "lv": lv, "w": x["w"], "text": x["text"]})
(DIR / "level-test.json").write_text(json.dumps(test, ensure_ascii=False, indent=1))
from collections import Counter
print("測試句", len(test), dict(Counter(x["lv"] for x in test)))
