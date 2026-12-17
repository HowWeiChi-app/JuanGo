#!/usr/bin/env python3
"""實驗：加一個語意特徵，模型會不會比較準？

  venv/bin/python tools/phrase-model/experiment.py freeze   抽 50 題新考題、訓練兩個模型、把它們的答案先存死
  （用 label.py --round2 標那 50 題）
  venv/bin/python tools/phrase-model/experiment.py score    對答案

兩個模型用同一批訓練資料、同樣設定，只差「跟卡片例句像不像」這一欄。
特徵只用 App 執行時拿得到的東西（英文句子、片語的英文例句），不用中譯。
"""
import json, random, re, subprocess, sys, tempfile
from math import comb
from pathlib import Path
import numpy as np
from sklearn.model_selection import GroupKFold, cross_val_score
from sklearn.tree import DecisionTreeClassifier, export_text
sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import extract

DIR = HERE.parents[1] / "dist/phrase-model"
load = lambda n: json.loads((DIR / n).read_text())
cands = {c["id"]: c for c in load("candidates.json")}
test1 = set(load("test_ids.json"))
T2, PRED = DIR / "test2_ids.json", DIR / "pred2.json"

def round2_ids():
    # 和 label.py 同一套出題順序，取第 151～200 題
    src = (HERE / "label.py").read_text()
    ns = {"__file__": str(HERE / "label.py")}
    exec(src[:src.index("# 前 150 題")], ns)
    order = [c["id"] for c in ns["order"]]
    assert set(order[:150]) == test1, "出題順序和第一輪對不上"
    return order[150:200]

WORD = re.compile(r"(?:[^\W\d_]|['’])+")
BE = set("am is are was were be been being".split())
def span(text, start, end, gap):
    m = list(WORD.finditer(text))
    idx = [start] + list(range(start + 1 + gap, end))
    if len(idx) > 1 and m[start].group().lower() in BE: idx = idx[1:]
    u = lambda k: len(text[:k].encode("utf-16-le")) // 2
    return {"text": text, "ranges": [[u(m[i].start()), u(m[i].end())] for i in idx]}

def similarities():
    examples = {}
    for p in extract.phrases():
        heads, tail = extract.patterns(p)
        for s in p.get("senses") or []:
            e = s.get("example_en")
            hit = e and next(extract.find(extract.tokens(e), heads, tail), None)
            if hit: examples.setdefault(p["phrase"], []).append(span(e, *hit))
    items = [{"id": i, "target": span(c["sentence"], c["start"], c["end"], c["gap"]),
              "examples": [x for x in examples.get(c["phrase"], []) if x["text"] != c["sentence"]]}
             for i, c in cands.items()]
    with tempfile.TemporaryDirectory() as d:
        (Path(d) / "in.json").write_text(json.dumps(items, ensure_ascii=False))
        subprocess.run(["swift", str(HERE / "sim.swift"), f"{d}/in.json", f"{d}/out.json"], check=True)
        return json.loads((Path(d) / "out.json").read_text())

def base_features():
    src = (HERE / "train.py").read_text()
    ns = {"__file__": str(HERE / "train.py")}
    exec(src[:src.index("cands = {c")], ns)
    return ns["features"]

def freeze():
    if PRED.exists(): sys.exit("答案已經存死了，不重做（重做等於可以挑結果）")
    ids2 = round2_ids()
    haiku, sim, features = load("haiku.json"), similarities(), base_features()
    held = {cands[i]["sentence"] for i in test1 | set(ids2)}
    rows = [i for i, v in haiku.items() if v in ("y", "n") and i in cands and cands[i]["sentence"] not in held]
    y = np.array([haiku[i] == "y" for i in rows])
    groups = [cands[i]["sentence"] for i in rows]
    def old(i): return list(features(cands[i]).values())
    def new(i): return old(i) + [sim.get(i, -1.0), float(i in sim)]
    out = {"rule": {i: bool(cands[i]["rule"]) for i in ids2}, "haiku": {i: haiku.get(i) == "y" for i in ids2}}
    print(f"訓練 {len(rows)} 題，新考題 {len(ids2)} 題")
    for name, f in (("old", old), ("new", new)):
        X = np.array([f(i) for i in rows])
        m = DecisionTreeClassifier(max_depth=5, min_samples_leaf=5, random_state=0)
        cv = cross_val_score(m, X, y, groups=groups, cv=GroupKFold(5))
        m.fit(X, y)
        out[name] = {i: bool(p) for i, p in zip(ids2, m.predict(np.array([f(i) for i in ids2])))}
        print(f"{name}: 訓練資料內交叉驗證（跟 Haiku 的答案比）{cv.mean():.1%}")
        if name == "new":
            names = list(features(cands[rows[0]])) + ["跟卡片例句的相似度", "有例句可比"]
            print(f"  這個特徵在樹裡的重要度：{m.feature_importances_[-2]:.0%}")
    T2.write_text(json.dumps(ids2))
    PRED.write_text(json.dumps(out))
    print("兩個模型對新 50 題的答案已存死：dist/phrase-model/pred2.json")

def score():
    ids2, pred, labels = load("test2_ids.json"), load("pred2.json"), load("labels.json")
    truth = {i: labels[i] == "y" for i in ids2 if labels.get(i) in ("y", "n")}
    n, pos = len(truth), sum(truth.values())
    print(f"新考題 {n} 題（片語 {pos}、不是 {n - pos}）")
    for key, name in (("rule", "現在的規則"), ("old", "原本的模型"), ("new", "加語意的模型"), ("haiku", "直接問 Haiku")):
        p = pred[key]
        ok = sum(p[i] == v for i, v in truth.items())
        print(f"{name:<8} 對 {ok}/{n}（{ok/n:.0%}）  片語抓到 {sum(p[i] and v for i, v in truth.items())}/{pos}  標錯 {sum(p[i] and not v for i, v in truth.items())}")
    b = sum(pred["new"][i] == v != pred["old"][i] for i, v in truth.items())
    c = sum(pred["old"][i] == v != pred["new"][i] for i, v in truth.items())
    k = b + c
    pval = min(1, 2 * sum(comb(k, j) for j in range(min(b, c) + 1)) / 2**k) if k else 1
    print(f"新對舊錯 {b} 題，舊對新錯 {c} 題（McNemar p = {pval:.2f}）")

{"freeze": freeze, "score": score}[sys.argv[1]]()
