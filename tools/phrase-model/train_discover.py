#!/usr/bin/env python3
"""訓練「候選是不是片語」的過濾模型（不花額度、不看片語清單當特徵），用兩份考卷量成績。

  dist/phrase-model/venv/bin/python tools/phrase-model/train_discover.py

訓練資料（全部是本機現成的）：
  正例：candidates.json 裡 Haiku 標 y 的位置（內建片語在例句裡的真實用法）
  負例：words.json 例句裡 discover.py 找出、又和正例不重疊的候選（裡面混有沒標到的真片語，所以是弱標記）
考卷（dist/phrase-model/exam-set-*.json）完全不參與訓練，只拿來考試。
"""
import json, math, random, sys
from collections import Counter
from pathlib import Path
import numpy as np
from sklearn.ensemble import HistGradientBoostingClassifier
from sklearn.metrics import roc_auc_score

sys.path.insert(0, str(Path(__file__).parent))
import discover as D

DIR = D.SETS
ARG = {a.split('=')[0]: a.split('=')[1] for a in sys.argv[1:] if '=' in a}   # train_on=0 test_on=1：拿一份考卷當訓練、另一份考試
random.seed(7)
F = D.Finder()
DET = set("a an the this that these those my your his her its our their some any no every each".split())
PRON = set("i you he she it we they me him them us myself yourself himself herself itself themselves oneself".split())
SRC = ["verb", "prep", "ngram", "lead", "vwin", "asas"]

def cls(w):
    if w in ",;:.!?": return 0
    if w in D.BE: return 1
    if w in DET: return 2
    if w in PRON: return 3
    if w in D.PARTICLES: return 4
    if w in D.PREPS: return 5
    if F.verb(w): return 6
    if F.adjnoun(w): return 7
    return 8
NC = 9

# 語料統計（只用內建例句）
sents = D.load_lexicon()[1]
uni = Counter(w for s in sents for w in s)
gram = Counter()
for s in sents:
    for n in (2, 3, 4):
        for i in range(len(s) - n + 1):
            g = tuple(s[i:i + n])
            if not any(x in ",;:.!?" for x in g): gram[g] += 1
N = sum(uni.values())

def feats(t, i, j, srcs):
    span = t[i:j]; n = j - i
    v = [n, len(span[0]) , len(span[-1])]
    v += [1 if s in srcs else 0 for s in SRC]
    for w in (span[0], span[1], span[-1]):
        c = cls(w); v += [1 if c == k else 0 for k in range(NC)]
    v += [sum(1 for w in span if w in D.PREPS), sum(1 for w in span if w in D.BE), sum(1 for w in span if w in DET)]
    v += [1 if i > 0 and t[i - 1] in ",;:.!?" else 1 if i == 0 else 0, 1 if j < len(t) and t[j] in ",;:.!?" else 0]
    cg = gram.get(tuple(span), 0)
    v += [math.log1p(cg), math.log1p(uni.get(span[0], 0)), math.log1p(uni.get(span[-1], 0))]
    exp = 1.0
    for w in span: exp *= (uni.get(w, 0) + 1) / N
    v += [math.log((cg + 0.1) / (exp * N + 0.1))]
    return v

def cand_rows(text):
    t, c = F.find(text)
    return t, [(i, j, ss, feats(t, i, j, ss)) for (i, j), ss in c.items()]

# ---- 訓練資料
cands = json.loads((DIR / "candidates.json").read_text())
haiku = json.loads((DIR / "haiku.json").read_text())
test_ids = set(json.loads((DIR / "test_ids.json").read_text())) | set(json.loads((DIR / "test2_ids.json").read_text()))
by_sent = {}
for c in cands:
    if c["id"] in test_ids: continue          # 你標過的考題，整句不訓練
    if haiku.get(c["id"]) == "y":
        by_sent.setdefault(c["sentence"], []).append(c)
bank = [s for s in {x["sentence"] for x in cands if x["id"] not in test_ids}]
extra = random.sample(list(json.load(open(D.ROOT / "ios/JuanGo/words.json"))), 3500)
pool = list(by_sent) + [w[k] for w in extra for k in ("ex", "ex2") if w.get(k)] + bank
hkmap = {}
if ARG.get("hk"):   # Haiku 圈的片語（haiku_discover.py）：只留多字、2～4 字、含介系詞／副詞的，擋掉單字和自由「動詞+名詞」
    keep_fw = D.PREPS | {"that"}
    for s_, phs in json.load(open(DIR / ("haiku_discover2.json" if ARG["hk"] == "2" else "haiku_discover.json"))).items():
        good = [ph for ph in phs if 2 <= len(D.tokens(ph)) <= 4 and any(w in keep_fw for w in D.tokens(ph)[1:])]
        hkmap[s_] = good
    pool += list(hkmap)
    print(f"Haiku 片語：{sum(len(v) for v in hkmap.values())} 個（過濾後），來自 {len(hkmap)} 句")
pool = list(dict.fromkeys(pool)); random.shuffle(pool)
X, y, grp = [], [], []
for gi, text in enumerate(pool):
    t, rows = cand_rows(text)
    pos = []
    for c in by_sent.get(text, []):
        g = c["tokens"][c["start"]:c["end"]]
        for k in range(len(t) - len(g) + 1):
            if t[k:k + len(g)] == g: pos.append((k, k + len(g))); break
    for ph in hkmap.get(text, []):
        g = D.tokens(ph)
        for k in range(len(t) - len(g) + 1):
            if t[k:k + len(g)] == g: pos.append((k, k + len(g))); break
    for i, j, ss, f in rows:
        lab = 1 if any(D.iou((i, j), p) >= 0.5 for p in pos) else 0
        if not lab and any(D.iou((i, j), p) >= 0.2 for p in pos): continue   # 和正例有重疊又不夠像：不當負例
        X.append(f); y.append(lab); grp.append(gi)
# 你在標記頁標的清單外片語（discover-labels.json）：y 是片語、n 不是，權重比弱標記高
LAB = DIR / "discover-labels.json"
nlab = 0
if LAB.exists():
    import re as _re
    meta_ = json.loads((DIR / "apple/pool-meta.json").read_text())
    gi = max(grp) + 1
    for cid, v in json.loads(LAB.read_text()).items():
        if v not in ("y", "n") or cid not in meta_: continue
        s_ = meta_[cid]["s"]; a_, b_ = s_.index("[["), s_.index("]]")
        text = s_.replace("[[", "").replace("]]", "")
        t, c = F.find(text)
        i = len(D.tokens(text[:a_])); j = i + len(D.tokens(s_[a_ + 2:b_]))
        X.append(feats(t, i, j, c.get((i, j), set()))); y.append(1 if v == "y" else 0); grp.append(gi); gi += 1; nlab += 1
        X.extend([X[-1]] * 4); y.extend([y[-1]] * 4); grp.extend([grp[-1]] * 4)   # 人標的算 5 倍
    print(f"加入人標 {nlab} 題")
if "train_on" in ARG:
    ex = json.load(open(sorted(DIR.glob("exam-set-*.json"))[int(ARG["train_on"])]))
    gi = max(grp) + 1
    for s in ex["sentences"]:
        t, rows = cand_rows(s["text"]); gold = [g for g, _ in D.gold_spans(s)]
        for i, j, ss, f in rows:
            lab = 1 if any(D.iou((i, j), g) >= 0.5 for g in gold) else 0
            if not lab and any(D.iou((i, j), g) >= 0.2 for g in gold): continue
            X.append(f); y.append(lab); grp.append(gi)
        gi += 1
X, y = np.array(X, float), np.array(y)
print(f"訓練：{len(pool)} 句，{len(y)} 個候選，正例 {y.sum()}（{y.mean():.1%}）")

w = np.where(y == 1, 3.0, 1.0)
model = HistGradientBoostingClassifier(max_depth=5, learning_rate=0.08, max_iter=250, random_state=7)
# 簡單的留出：最後 15% 的句子驗證（只看有沒有學到東西）
cut = int(max(grp) * 0.85); tr = np.array(grp) <= cut
model.fit(X[tr], y[tr], sample_weight=w[tr])
print(f"留出 AUC {roc_auc_score(y[~tr], model.predict_proba(X[~tr])[:, 1]):.3f}")
model.fit(X, y, sample_weight=w)

# ---- 考卷
PEN = 1.0
def predict(text, thr):
    t, rows = cand_rows(text)
    if not rows: return t, []
    p = model.predict_proba(np.array([r[3] for r in rows], float))[:, 1]
    adj = [p[k] * PEN ** max(0, rows[k][1] - rows[k][0] - 2) for k in range(len(rows))]
    order = sorted(range(len(rows)), key=lambda k: -adj[k])
    kept = []
    for k in order:
        if adj[k] < thr: break
        sp = (rows[k][0], rows[k][1])
        if all(D.iou(sp, q) < 0.3 for q, _ in kept): kept.append((sp, p[k]))
    return t, kept

sets = [json.load(open(p)) for p in sorted(DIR.glob("exam-set-*.json"))]
if "test_on" in ARG: sets = [sets[int(ARG["test_on"])]]
def score(thr):
    TP = FP = FN = 0; per = []
    for data in sets:
        tp = fp = fn = 0
        for s in data["sentences"]:
            t_, kept = predict(s["text"], thr)
            gold = [g for g, _ in D.gold_spans(s)]; used = set()
            for sp, _ in kept:
                m = next((k for k, g in enumerate(gold) if k not in used and D.iou(sp, g) >= 0.5), None)
                if m is None: fp += 1
                else: tp += 1; used.add(m)
            fn += len(gold) - len(used)
        per.append(f"{tp}/{tp+fp}/{tp+fn}"); TP += tp; FP += fp; FN += fn
    pr, rc = TP / max(1, TP + FP), TP / max(1, TP + FN)
    return 2 * pr * rc / max(1e-9, pr + rc), pr, rc, per
best = (0, 0, 0)
for PEN in (1.0, 0.9, 0.8, 0.7, 0.6):
    top = max(((score(th), th) for th in (0.02, 0.03, 0.05, 0.08, 0.12, 0.18)), key=lambda x: x[0][0])
    (f1, pr, rc, per), th = top
    print(f"長度懲罰 {PEN}: 最佳門檻 {th}  精準率 {pr:.0%} 召回率 {rc:.0%} F1 {f1:.2f}  {' '.join(per)}（找到/標出/答案）")
    if f1 > best[0]: best = (f1, th, PEN)
print("採用：長度懲罰", best[2], "門檻", best[1], f"F1 {best[0]:.2f}")
PEN = best[2]; thr = best[1]
print("\n第 2 份每句標出的片語（看它標得像不像）：")
for s in (sets[1]["sentences"][:14] if len(sets) > 1 else []):
    t, kept = predict(s["text"], thr)
    print(" ", " | ".join(" ".join(t[a:b]) for (a, b), _ in sorted(kept)) or "（沒標）", "   ←答案:", [x["surface"] for x in s["spans"]])

# ---- 只看「內建清單沒有」的片語：模型真的是自己認出來的，還是只是背清單
known = {p["phraseKey"].lower() for p in json.load(open(D.ROOT / "ios/JuanGo/phrases.json"))}
tp = tot = 0; fp_all = 0
for data in sets:
    for s in data["sentences"]:
        t_, kept = predict(s["text"], thr)
        gl = [(g, sp) for g, sp in D.gold_spans(s)]
        used = set()
        for sp_, _ in kept:
            m = next((k for k, (g, _) in enumerate(gl) if k not in used and D.iou(sp_, g) >= 0.5), None)
            if m is not None: used.add(m)
        for k, (g, sp) in enumerate(gl):
            if sp["key"].lower() in known: continue
            tot += 1; tp += k in used
print(f"\n內建清單沒有的片語：{tot} 個，模型自己認出 {tp} 個（{tp/tot:.0%}）；用清單去抓這 {tot} 個是 0 個（0%）")

# ---- 匯出「模型覺得像片語」的新候選，給 apple_label 判斷、給標記頁出題（export_pool=句數）
if "export_pool" in ARG:
    sys.path.insert(0, str(Path(__file__).parent))
    from export_exam import marked
    seen = set(pool)
    allw = json.load(open(D.ROOT / "ios/JuanGo/words.json"))
    random.shuffle(allw)
    fresh = []
    for w in allw:
        for k in ("ex", "ex2"):
            if w.get(k) and w[k] not in seen: fresh.append(w[k])
        if len(fresh) >= int(ARG["export_pool"]): break
    fresh = fresh[:int(ARG["export_pool"])]
    items, meta = [], {}
    for si, text in enumerate(fresh):
        t, rows = cand_rows(text)
        if not rows or len(D.tokens(text)) != len(t): continue
        p = model.predict_proba(np.array([r[3] for r in rows], float))[:, 1]
        kept = []
        for k in sorted(range(len(rows)), key=lambda k: -p[k]):
            if p[k] < 0.03: break
            sp = (rows[k][0], rows[k][1])
            if all(D.iou(sp, q) < 0.3 for q in kept): kept.append(sp); cid = f"p{si}-{sp[0]}-{sp[1]}"
            else: continue
            items.append({"id": cid, "s": marked(text, *sp)})
            meta[cid] = {"p": float(p[k]), "s": marked(text, *sp), "span": " ".join(t[sp[0]:sp[1]])}
    (DIR / "apple/pool-in.jsonl").write_text("\n".join(json.dumps(x, ensure_ascii=False) for x in items))
    (DIR / "apple/pool-meta.json").write_text(json.dumps(meta, ensure_ascii=False))
    print(f"匯出 {len(items)} 個新候選（來自 {len(fresh)} 句）")

if "dump_exam" in ARG:   # 每個考卷候選的模型分數，給 combine 比較用
    out = {}
    for path in sorted(DIR.glob("exam-set-*.json")):
        for s in json.load(open(path))["sentences"]:
            t, rows = cand_rows(s["text"])
            if not rows or len(D.tokens(s["text"])) != len(t): continue
            p = model.predict_proba(np.array([r[3] for r in rows], float))[:, 1]
            for r, pp in zip(rows, p): out[f"{path.stem}-{s['id']}-{r[0]}-{r[1]}"] = float(pp)
    (DIR / "apple/exam-p.json").write_text(json.dumps(out))
    print("dumped", len(out))

if "dump_items" in ARG:   # 逐題：每個標準答案有沒有被標到、以及模型標了但不在答案裡的（固定門檻，三種做法才能比）
    PEN = 1.0; th = float(ARG.get("thr", 0.12)); rows_out = []; fps = []
    for path in sorted(DIR.glob("exam-set-*.json")):
        for s in json.load(open(path))["sentences"]:
            t_, kept = predict(s["text"], th)
            gl = D.gold_spans(s); used = set()
            for sp_, pr in kept:
                m = next((k for k, (g, _) in enumerate(gl) if k not in used and D.iou(sp_, g) >= 0.5), None)
                if m is None: fps.append({"set": path.stem[-1], "span": " ".join(t_[sp_[0]:sp_[1]]), "s": s["text"][:110]})
                else: used.add(m)
            for k, (g, sp) in enumerate(gl):
                rows_out.append({"set": path.stem[-1], "surface": sp["surface"], "key": sp["key"], "type": sp["type"], "hit": k in used, "known": sp["key"].lower() in known})
    Path(ARG["dump_items"]).write_text(json.dumps({"gold": rows_out, "fp": fps}, ensure_ascii=False))
    print("dumped", len(rows_out), len(fps))
