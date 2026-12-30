#!/usr/bin/env python3
"""用已訓練的模型檢查規則標註：規則說是、模型很不同意 → 不計分；規則沒標、模型很有把握 → 也不計分。只放寬、不新增片語。
  venv-nn/bin/python tools/phrase-model/v2_filter.py tag=v2b in=train-v3-raw.json out=train-v3.json"""
import json, sys
from v2_train import *
tok = AutoTokenizer.from_pretrained(OUTM); model = AutoModelForTokenClassification.from_pretrained(OUTM).to(dev)
rows = json.load(open(V2 / ARG["in"])); rows.sort(key=lambda r: len(r["s"])); t0 = time.time()
P = probs(model, tok, [r["s"] for r in rows], 128); a = b = 0
for r, wp in zip(rows, P):
    m = set(r["m"]); keep = []
    for x, y in r["y"]:
        q = float(np.mean([1 - wp[i][0] for i in range(x, min(y, len(wp)))]))
        if q < 0.25: m |= set(range(x, y)); a += 1
        else: keep.append([x, y])
    cov = {i for x, y in keep for i in range(x, y)}
    for x, y, sc in decode(wp):
        if sc > 0.7 and not cov & set(range(x, y)) and not m & set(range(x, y)) and not any(iou((x, y), q) >= 0.5 for q in r.get("n", [])): m |= set(range(x, y)); b += 1
    r["y"] = keep; r["m"] = sorted(m - cov)
json.dump(rows, open(V2 / ARG["out"], "w"), ensure_ascii=False)
print(f"{len(rows)} 句：規則標註改不計分 {a}、模型多標改不計分 {b}，剩片語 {sum(len(r['y']) for r in rows)}，{time.time()-t0:.0f}s")
