"""用考卷比較 CoreML 版本（fp16 / int8）的準度：venv-nn/bin/python eval_coreml.py <mlpackage 檔名>"""
import json, re, sys, numpy as np, coremltools as ct
from pathlib import Path
from transformers import AutoTokenizer
D = Path(__file__).resolve().parents[3] / "dist/phrase-model"; L = 96; thr = 0.6
WORD = re.compile(r"(?:[^\W\d_]|['’])+|[,;:.!?]"); low = lambda ws: [w.lower().replace("’", "'") for w in ws]
tok = AutoTokenizer.from_pretrained(D / "bert-all-MiniLM-L6-v2"); ml = ct.models.MLModel(str(D / sys.argv[1]))
def spans(s):
    ws = WORD.findall(s); e = tok([ws], is_split_into_words=True, truncation=True, max_length=L, padding="max_length", return_tensors="np")
    lg = ml.predict({"ids": e["input_ids"].astype(np.int32), "mask": e["attention_mask"].astype(np.int32)})["logits"][0]
    p = np.exp(lg - lg.max(-1, keepdims=True)); p /= p.sum(-1, keepdims=True)
    wp = np.zeros((len(ws), 3)); wp[:, 0] = 1; prev = None
    for j, wid in enumerate(e.word_ids(0)):
        if wid is not None and wid != prev: wp[wid] = p[j]
        prev = wid
    out, k = [], 0
    while k < len(ws):
        if wp[k, 1] > max(wp[k, 0], wp[k, 2]) * 0.5 and wp[k, 1] > 0.1:
            x = k + 1
            while x < len(ws) and wp[x, 2] > wp[x, 0]: x += 1
            if x - k >= 2 and np.mean([wp[k, 1]] + [wp[y, 2] for y in range(k + 1, x)]) >= thr: out.append((k, x))
            k = x
        else: k += 1
    return out
def iou(a, b): return max(0, min(a[1], b[1]) - max(a[0], b[0])) / (max(a[1], b[1]) - min(a[0], b[0]))
def find(ws, ph):
    g = low(WORD.findall(ph))
    for k in range(len(ws) - len(g) + 1):
        if ws[k:k + len(g)] == g: return k, k + len(g)
tp = fp = fn = 0
for f in sorted(D.glob("exam-set-[123].json")):
    for x in json.load(open(f))["sentences"]:
        ws = low(WORD.findall(x["text"])); gs = [r for r in (find(ws, sp["surface"]) for sp in x["spans"]) if r]; used = set()
        for p in spans(x["text"]):
            m = next((k for k, g in enumerate(gs) if k not in used and iou(p, g) >= 0.5), None)
            if m is None: fp += 1
            else: tp += 1; used.add(m)
        fn += len(gs) - len(used)
pr, rc = tp / max(1, tp + fp), tp / max(1, tp + fn)
print(f"{sys.argv[1]}: 精準率 {pr:.0%} 召回率 {rc:.0%} F1 {2*pr*rc/(pr+rc):.2f}  抓到{tp}/標出{tp+fp}/答案{tp+fn}")
