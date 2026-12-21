#!/usr/bin/env python3
"""用分級測試題的答案鍵量模型（不訓練）。答案鍵 = 兩位老師同意的 + 你在標記頁判斷的（Y 加入、N 移除）。
沒被任何人判斷過的爭議句子不計分。  dist/phrase-model/venv-nn/bin/python tools/phrase-model/eval_level.py"""
import json, re, numpy as np, torch
from pathlib import Path
from transformers import AutoModelForTokenClassification, AutoTokenizer
D = Path(__file__).resolve().parents[2] / "dist/phrase-model"
WORD = re.compile(r"(?:[^\W\d_]|['’])+|[,;:.!?]")
low = lambda ws: [w.lower().replace("’", "'") for w in ws]
t = {x["id"]: x for x in json.load(open(D / "level-test.json"))}
import os
k = json.load(open(D / os.environ.get("KEYF", "level-test-key.json"))); key = {s: set(p.lower() for p in v) for s, v in k["key"].items()}; disputed = set(k["disputed"])
for item, ans in json.load(open(D / "discover-labels.json")).items():
    sid, ph = item.split("|", 1); ans = ans if isinstance(ans, str) else ans.get("ans", "")
    if ans == "y": key.setdefault(sid, set()).add(ph.lower())
    elif ans == "n": key.setdefault(sid, set()).discard(ph.lower())
judged = {i.split("|")[0] for i in json.load(open(D / "discover-labels.json"))}
evalset = [s for s in t if s not in disputed or s in judged]   # 沒判斷過的爭議句不計
gold = {}
for s in evalset:
    ws = low(WORD.findall(t[s]["text"])); g = []
    for ph in key.get(s, set()):
        pw = low(WORD.findall(ph))
        for a in range(len(ws) - len(pw) + 1):
            if ws[a:a + len(pw)] == pw: g.append((a, a + len(pw))); break
    gold[s] = g
def iou(a, b): return max(0, min(a[1], b[1]) - max(a[0], b[0])) / (max(a[1], b[1]) - min(a[0], b[0]))
def predict(model, tok, sents):
    out = []
    for s in sents:
        ws = WORD.findall(s); e = tok([ws], is_split_into_words=True, truncation=True, max_length=96, return_tensors="pt")
        with torch.no_grad(): p = torch.softmax(model(**e).logits[0], -1).numpy()
        wp = np.zeros((len(ws), 3)); wp[:, 0] = 1; prev = None
        for j, wid in enumerate(e.word_ids(0)):
            if wid is not None and wid != prev and wid < len(ws): wp[wid] = p[j]
            prev = wid
        sp, i = [], 0
        while i < len(ws):
            if wp[i, 1] > max(wp[i, 0], wp[i, 2]) * 0.5 and wp[i, 1] > 0.1:
                x = i + 1
                while x < len(ws) and wp[x, 2] > wp[x, 0]: x += 1
                if x - i >= 2: sp.append((i, x, float(np.mean([wp[i, 1]] + [wp[y, 2] for y in range(i + 1, x)]))))
                i = x
            else: i += 1
        out.append(sp)
    return out
def score(preds, thr):
    tp = fp = fn = 0
    for s, ps in zip(evalset, preds):
        kept = [p for p in ps if p[2] >= thr]; used = set()
        for p in kept:
            m = next((j for j, g in enumerate(gold[s]) if j not in used and iou(p[:2], g) >= 0.5), None)
            if m is None: fp += 1
            else: tp += 1; used.add(m)
        fn += len(gold[s]) - len(used)
    pr = tp / max(1, tp + fp); rc = tp / max(1, tp + fn)
    return pr, rc, 2 * pr * rc / max(1e-9, pr + rc)
print(f"評分句子 {len(evalset)}（答案鍵含 {sum(len(v) for v in gold.values())} 個片語）")
for name in os.environ.get("MODELS", "bert-all-MiniLM-L6-v2,bert-minilm_news,bert").split(","):   # MODELS=a,b 指定要評的模型
    p = D / name
    if not p.exists(): print(name, "沒有這個模型"); continue
    tok = AutoTokenizer.from_pretrained(p); mdl = AutoModelForTokenClassification.from_pretrained(p).eval()
    preds = predict(mdl, tok, [t[s]["text"] for s in evalset])
    for thr in (0.3, 0.5, 0.7):
        pr, rc, f1 = score(preds, thr)
        print(f"{name:24s} 門檻{thr}：精準率 {pr:.0%}  召回率 {rc:.0%}  F1 {f1:.2f}")
