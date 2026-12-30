#!/usr/bin/env python3
"""實驗二：加詞性、用完整的上下文向量，哪種組合最好？

  venv/bin/python tools/phrase-model/experiment2.py compare

只在 Haiku 標的訓練資料裡做交叉驗證來選模型。兩批人標的考題（150 + 50）答案都看過了，
它們的句子整句排除，不訓練也不拿來選。選出冠軍之後要用全新的考題驗一次才算數。
"""
import json, re, subprocess, sys, tempfile
from pathlib import Path
import numpy as np
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import balanced_accuracy_score
from sklearn.model_selection import GroupKFold, cross_val_predict
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import StandardScaler
from sklearn.tree import DecisionTreeClassifier

HERE = Path(__file__).resolve().parent
DIR = HERE.parents[1] / "dist/phrase-model"
load = lambda n: json.loads((DIR / n).read_text())
cands = {c["id"]: c for c in load("candidates.json")}
WORD = re.compile(r"(?:[^\W\d_]|['’])+")

def raw_features():
    cache = DIR / "features2.json"
    if cache.exists(): return json.loads(cache.read_text())
    items = []
    for i, c in cands.items():
        s = c["sentence"]; m = list(WORD.finditer(s))
        u = lambda k: len(s[:k].encode("utf-16-le")) // 2
        r = lambda k: [u(m[k].start()), u(m[k].end())]
        idx = [c["start"]] + list(range(c["start"] + 1 + c["gap"], c["end"]))
        items.append({"id": i, "text": s, "ranges": [r(k) for k in idx], "next": r(c["end"]) if c["end"] < len(m) else None})
    with tempfile.TemporaryDirectory() as d:
        (Path(d) / "in.json").write_text(json.dumps(items, ensure_ascii=False))
        subprocess.run(["swift", str(HERE / "features2.swift"), f"{d}/in.json", str(cache)], check=True)
    return json.loads(cache.read_text())

def base_features():
    src = (HERE / "train.py").read_text()
    ns = {"__file__": str(HERE / "train.py")}
    exec(src[:src.index("cands = {c")], ns)
    return ns["features"]

TAGS = ["Verb", "Noun", "Adjective", "Adverb", "Preposition", "Particle", "Determiner", "Pronoun", "Conjunction"]
def compare():
    raw, features = raw_features(), base_features()
    haiku = load("haiku.json")
    seen = {cands[i]["sentence"] for i in load("test_ids.json") + load("test2_ids.json")}
    rows = [i for i, v in haiku.items() if v in ("y", "n") and i in raw and cands[i]["sentence"] not in seen]
    y = np.array([haiku[i] == "y" for i in rows])
    surface = np.array([list(features(cands[i]).values()) for i in rows])
    pos = np.array([[float(t == k) for t in raw[i]["pos"] for k in TAGS] for i in rows])
    vec = np.array([raw[i]["vec"] for i in rows])
    tree = lambda: DecisionTreeClassifier(max_depth=5, min_samples_leaf=5, random_state=0)
    lr = lambda C: make_pipeline(StandardScaler(), LogisticRegression(C=C, max_iter=5000))
    configs = [
        ("A 原本：外形＋決策樹", surface, tree()),
        ("B 外形＋詞性＋決策樹", np.hstack([surface, pos]), tree()),
        ("C 外形＋詞性＋邏輯迴歸", np.hstack([surface, pos]), lr(1)),
        ("D 只有向量＋邏輯迴歸", vec, lr(0.01)),
        ("E 全部＋邏輯迴歸", np.hstack([surface, pos, vec]), lr(0.01)),
    ]
    sent = np.array([cands[i]["sentence"] for i in rows])
    phrase = np.array([cands[i]["phrase"] for i in rows])
    print(f"{len(rows)} 題（是 {int(y.sum())}、不是 {int((~y).sum())}），全部按是 {y.mean():.1%}")
    print("組合 | 沒看過的句子：準確率 / 平衡準確率 | 沒看過的片語：準確率 / 平衡準確率")
    for name, X, m in configs:
        cells = []
        for g in (sent, phrase):
            p = cross_val_predict(m, X, y, groups=g, cv=GroupKFold(5))
            cells.append(f"{(p == y).mean():.1%} / {balanced_accuracy_score(y, p):.1%}")
        print(name, "|", cells[0], "|", cells[1])

{"compare": compare}[sys.argv[1]]()
