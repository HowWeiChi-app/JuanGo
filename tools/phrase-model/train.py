#!/usr/bin/env python3
"""訓練「這幾個字在這句裡是不是片語」：用 Haiku 標的題目訓練，用人標的 150 題考試，比較規則、模型、Haiku。

第一次：python3 -m venv dist/phrase-model/venv && dist/phrase-model/venv/bin/pip install scikit-learn
之後：  dist/phrase-model/venv/bin/python tools/phrase-model/train.py
輸出：dist/phrase-model/model.json（決策樹，App 之後可以直接讀）
"""
import json, sys
from pathlib import Path
import numpy as np
from sklearn.metrics import accuracy_score, precision_recall_fscore_support
from sklearn.tree import DecisionTreeClassifier, export_text

DIR = Path(__file__).resolve().parents[2] / "dist/phrase-model"
TYPES = ["phrasal_verb", "verb_preposition", "adjective_preposition", "collocation", "prepositional_phrase", "fixed_expression"]
DET = set("a an the this that these those my your his her its our their some any no".split())
PRON = set("me you him her it us them this that myself yourself himself herself itself ourselves themselves".split())
PREP = set("in on at of for to from with by about into over under after before between through".split())
BE = set("am is are was were be been being".split())
ADV = set("very so too really quite more most not just always never also still much".split())

def features(c):
    t, a, b, g = c["tokens"], c["start"], c["end"], c["gap"]
    gap = t[a + 1:a + 1 + g]
    f = {
        "中間幾個字": g,
        "中間全是代名詞": float(g > 0 and all(w in PRON for w in gap)),
        "中間有冠詞或所有格": float(any(w in DET for w in gap)),
        "中間有介系詞": float(any(w in PREP for w in gap)),
        "中間有be動詞": float(any(w in BE for w in gap)),
        "中間全是副詞": float(g > 0 and all(w in ADV or w.endswith("ly") for w in gap)),
        "可分離": float(c["separable"]),
        "片語在句首": float(a == 0),
        "片語在句尾": float(b == len(t)),
        "後面接冠詞": float(b < len(t) and t[b] in DET),
        "後面接代名詞": float(b < len(t) and t[b] in PRON),
        "前面是be動詞": float(a > 0 and t[a - 1] in BE),
        "前面是to": float(a > 0 and t[a - 1] == "to"),
    }
    for ty in TYPES: f["類型_" + ty] = float(c["type"] == ty)
    return f

def report(name, y, p):
    pr, rc, f1, _ = precision_recall_fscore_support(y, p, average="binary", zero_division=0)
    print(f"{name:<12} 準確率 {accuracy_score(y, p):6.1%}   標出來的有幾成是對的 {pr:6.1%}   真的片語抓到幾成 {rc:6.1%}   F1 {f1:.2f}")

cands = {c["id"]: c for c in json.loads((DIR / "candidates.json").read_text())}
path = DIR / "labels.json"
labels = json.loads(path.read_text()) if path.exists() else {}
test_ids = set(json.loads((DIR / "test_ids.json").read_text()))
hpath = DIR / "haiku.json"
if not hpath.exists(): sys.exit("還沒有 Haiku 的標記，先跑 haiku.py")
haiku = json.loads(hpath.read_text())
test = [(cands[i], v == "y") for i, v in labels.items() if v in ("y", "n") and i in test_ids]
if len(test) < 100: sys.exit(f"測試題目前標了 {len(test)} 題（跳過不算），至少要 100 題，再標一點。")
held = {cands[i]["sentence"] for i in test_ids}   # 測試題的句子整句都不進訓練
rows = [(cands[i], v == "y") for i, v in haiku.items() if v in ("y", "n") and i in cands and cands[i]["sentence"] not in held]

names = list(features(rows[0][0]))
X = np.array([[features(c)[n] for n in names] for c, _ in rows])
y = np.array([v for _, v in rows])
Xt = np.array([[features(c)[n] for n in names] for c, _ in test])
yt = np.array([v for _, v in test])
model = DecisionTreeClassifier(max_depth=5, min_samples_leaf=5, random_state=0)
model.fit(X, y)
print(f"訓練 {len(rows)} 題（Haiku 標，是 {int(y.sum())}、不是 {int((~y).sum())}），考試 {len(test)} 題（人標，是 {int(yt.sum())}、不是 {int((~yt).sum())}）")
report("現在的規則", yt, np.array([c["rule"] for c, _ in test]))
report("全部都說是", yt, np.ones_like(yt))
report("訓練的模型", yt, model.predict(Xt))
h = [(haiku.get(c["id"]), v) for c, v in test]
h = [(a == "y", v) for a, v in h if a in ("y", "n")]
if h: report(f"直接問Haiku" + ("" if len(h) == len(test) else f"({len(h)}題)"), np.array([v for _, v in h]), np.array([a for a, _ in h]))
print("\n模型學到的判斷方式：\n" + export_text(model, feature_names=names))
tr = model.tree_
def node(i):
    if tr.children_left[i] < 0:
        v = tr.value[i][0]; return {"p": round(float(v[1] / v.sum()), 4)}
    return {"f": names[tr.feature[i]], "le": float(tr.threshold[i]), "yes": node(tr.children_left[i]), "no": node(tr.children_right[i])}
(DIR / "model.json").write_text(json.dumps({"features": names, "tree": node(0)}, ensure_ascii=False, indent=1))
print("已存 dist/phrase-model/model.json")
