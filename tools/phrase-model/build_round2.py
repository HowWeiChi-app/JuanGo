#!/usr/bin/env python3
"""補標第二輪：用模型 B 先篩，挑「可能有片語」的句子，再混一些中間分數與沒片語的當反例。
  dist/phrase-model/venv-nn/bin/python tools/phrase-model/build_round2.py
輸出 dist/phrase-model/cc2-batch-items.json 與 cc2-chunk-NN.txt（每 60 句一份）"""
import json, random, re
from pathlib import Path
import numpy as np, torch
from transformers import AutoModelForTokenClassification, AutoTokenizer
DIR = Path(__file__).resolve().parents[2] / "dist/phrase-model"; ROOT = DIR.parents[1]
random.seed(2027)
WORD = re.compile(r"(?:[^\W\d_]|['’])+|[,;:.!?]")
dev = "mps" if torch.backends.mps.is_available() else "cpu"
tok = AutoTokenizer.from_pretrained(DIR / "bert-clean-ft")
m = AutoModelForTokenClassification.from_pretrained(DIR / "bert-clean-ft").to(dev).eval()

def maxscore(sents, bs=64):
    out = []
    for i in range(0, len(sents), bs):
        ws_list = [WORD.findall(s) for s in sents[i:i + bs]]
        enc = tok(ws_list, is_split_into_words=True, truncation=True, max_length=96, padding=True, return_tensors="pt")
        with torch.no_grad(): p = torch.softmax(m(**{k: v.to(dev) for k, v in enc.items()}).logits, -1).cpu().numpy()
        for b, ws in enumerate(ws_list):
            wp = np.zeros((len(ws), 3)); wp[:, 0] = 1; prev = None
            for j, wid in enumerate(enc.word_ids(b)):
                if wid is not None and wid != prev and wid < len(ws): wp[wid] = p[b, j]
                prev = wid
            best, k = 0.0, 0
            while k < len(ws):
                if wp[k, 1] > max(wp[k, 0], wp[k, 2]) * 0.5 and wp[k, 1] > 0.1:
                    e = k + 1
                    while e < len(ws) and wp[e, 2] > wp[e, 0]: e += 1
                    if e - k >= 2: best = max(best, float(np.mean([wp[k, 1]] + [wp[x, 2] for x in range(k + 1, e)])))
                    k = e
                else: k += 1
            out.append(best)
    return out

# 已經標過或當測試題的句子都排除
done = set(json.load(open(DIR / "clean5000.json")))
done |= {x["text"] for x in json.load(open(DIR / "cc-batch-items.json"))}
if (DIR / "level-test.json").exists(): done |= {x["text"] for x in json.load(open(DIR / "level-test.json"))}
words = json.load(open(ROOT / "ios/JuanGo/words.json"))
pool = sorted({s.strip() for w in words for s in (w.get("ex", ""), w.get("ex2", "")) if s and 4 <= len(s.split()) <= 40} - done)
print("候選句", len(pool))
sc = maxscore(pool)
hi = [s for s, v in zip(pool, sc) if v >= 0.6]; mid = [s for s, v in zip(pool, sc) if 0.2 <= v < 0.6]; lo = [s for s, v in zip(pool, sc) if v < 0.2]
print(f"高分 {len(hi)}  中間 {len(mid)}  低分 {len(lo)}")
pick = random.sample(hi, min(1300, len(hi))) + random.sample(mid, min(450, len(mid))) + random.sample(lo, min(270, len(lo)))
random.shuffle(pick)
items = [{"id": f"R{i:04d}", "text": s} for i, s in enumerate(pick)]
(DIR / "cc2-batch-items.json").write_text(json.dumps(items, ensure_ascii=False))
for c in range(0, len(items), 60):
    (DIR / f"cc2-chunk-{c // 60:02d}.txt").write_text("\n".join(f"{i + 1}. {x['text']}" for i, x in enumerate(items[c:c + 60])) + "\n")
print("共", len(items), "句，", (len(items) + 59) // 60, "份")
