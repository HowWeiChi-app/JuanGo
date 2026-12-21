#!/usr/bin/env python3
"""從分級測試題抽 100 句（每組 10 句），用目前的模型提議片語，產生標記佇列給手機標（label_discover.py）。
  dist/phrase-model/venv-nn/bin/python tools/phrase-model/build_level_queue.py
輸出 dist/phrase-model/discover-queue.json（舊的備份在 discover-queue.舊-208.json）。"""
import json, random, re, numpy as np, torch
from pathlib import Path
from transformers import AutoModelForTokenClassification, AutoTokenizer
DIR = Path(__file__).resolve().parents[2] / "dist/phrase-model"
WORD = re.compile(r"(?:[^\W\d_]|['’])+|[,;:.!?]")
tok = AutoTokenizer.from_pretrained(DIR / "bert-all-MiniLM-L6-v2")
m = AutoModelForTokenClassification.from_pretrained(DIR / "bert-all-MiniLM-L6-v2").eval()
THR = 0.3   # 寧可多給人標，後面用標記頁判斷
def spans(s):
    ws = WORD.findall(s); e = tok([ws], is_split_into_words=True, truncation=True, max_length=96, return_tensors="pt")
    with torch.no_grad(): p = torch.softmax(m(**e).logits[0], -1).numpy()
    wp = np.zeros((len(ws), 3)); wp[:, 0] = 1; prev = None
    for j, wid in enumerate(e.word_ids(0)):
        if wid is not None and wid != prev and wid < len(ws): wp[wid] = p[j]
        prev = wid
    out, k = [], 0
    while k < len(ws):
        if wp[k, 1] > max(wp[k, 0], wp[k, 2]) * 0.5 and wp[k, 1] > 0.1:
            x = k + 1
            while x < len(ws) and wp[x, 2] > wp[x, 0]: x += 1
            if x - k >= 2:
                sc = float(np.mean([wp[k, 1]] + [wp[y, 2] for y in range(k + 1, x)]))
                if sc >= THR: out.append((k, x, sc))
            k = x
        else: k += 1
    return ws, out
def marked(ws, text, a, b):
    ms = list(WORD.finditer(text))
    return text[:ms[a].start()] + "[[" + text[ms[a].start():ms[b-1].end()] + "]]" + text[ms[b-1].end():]
test = json.load(open(DIR / "level-test.json"))
rng = random.Random(33); q = []
for lv in ["1","2","3","4","5","6","雅思","托福"]:
    pool = [x for x in test if x["lv"] == lv]; rng.shuffle(pool)
    for x in pool[:10]:
        ws, sp = spans(x["text"])
        if not sp: sp = []
        for k, (a, b, sc) in enumerate(sp[:3]):
            q.append({"id": f"{x['id']}-{a}-{b}", "s": marked(ws, x["text"], a, b), "p": round(sc, 3), "lv": lv, "span": " ".join(ws[a:b])})
rng.shuffle(q)
(DIR / "discover-queue.json").write_text(json.dumps(q, ensure_ascii=False))
print("題目", len(q), "句數", len({x['id'].split('-')[0] for x in q}))
