#!/usr/bin/env python3
"""沿用第 4 輪的過濾結果（不重跑過濾，避免舊模型把新修正蓋掉）：標註沒變的片語，第 4 輪改成不計分的照舊；有改動的一律保留。
  python3 tools/phrase-model/v2_carry.py train-v6-raw.json train-v6.json"""
import json, sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from v2_rules import KEEP
from v2_build import W, lem
K = {tuple([lem(p.split()[0])] + p.split()[1:]) for p in KEEP}
V2 = Path(__file__).resolve().parents[2] / "dist/phrase-model/v2"
load = lambda f: {r["s"]: r for r in json.load(open(V2 / f))}
raw4, f4 = load("train-v4-raw.json"), load("train-v4.json"); rows = json.load(open(V2 / sys.argv[1])); d = k = 0
for r in rows:
    if r["s"] not in raw4: continue   # 造的句子不過濾
    a, b = raw4[r["s"]], f4[r["s"]]; ya, yb = ({tuple(x) for x in q["y"]} for q in (a, b)); m, keep = set(r["m"]), []
    ws = W(r["s"])
    for x in r["y"]:
        g = ws[x[0]:x[1]]
        if (lem(g[0]), *g[1:]) in K: keep.append(x)   # 固定說法不丟
        elif tuple(x) in ya and tuple(x) not in yb: m |= set(range(*x)); d += 1
        else: keep.append(x)
    cov = {i for x in keep for i in range(*x)}; add = set(b["m"]) - set(a["m"]) - cov; k += len(add - m); m |= add
    r["y"], r["m"] = keep, sorted(m - cov)
json.dump(rows, open(V2 / sys.argv[2], "w"), ensure_ascii=False)
print(f"{len(rows)} 句，片語改不計分 {d}、字改不計分 {k}，剩片語 {sum(len(r['y']) for r in rows)}")
