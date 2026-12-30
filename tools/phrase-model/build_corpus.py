#!/usr/bin/env python3
"""從真實新聞文章（CC-News，只串流、不全下載）取句子，當片語標記模型的訓練資料。
  dist/phrase-model/venv-nn/bin/python tools/phrase-model/build_corpus.py n=60000
輸出 dist/phrase-model/corpus.txt（一行一句，gitignored，不進 repo）"""
import random, re, sys
from pathlib import Path
from datasets import load_dataset

DIR = Path(__file__).resolve().parents[2] / "dist/phrase-model"
N = int({a.split("=")[0]: a.split("=")[1] for a in sys.argv[1:] if "=" in a}.get("n", 60000))
SPLIT = re.compile(r"(?<=[.!?])\s+(?=[A-Z\"“])")
random.seed(5); seen, out = set(), []
for i, r in enumerate(load_dataset("vblagoje/cc_news", split="train", streaming=True)):
    if i >= 40000 or len(out) >= N * 1.3: break
    if random.random() > 0.35: continue            # 隨機抽文章，分散網站
    got = 0
    for s in SPLIT.split(r["text"].replace("\n", " ")):
        s = s.strip(); w = s.split()
        if not (9 <= len(w) <= 32) or not s[0].isupper() or s[-1] not in ".!?\"”": continue
        if sum(c.isascii() for c in s) < len(s) * 0.98 or re.search(r"https?:|@|\d{4,}|©|\|", s): continue
        if s in seen: continue
        seen.add(s); out.append(s); got += 1
        if got >= 4: break                           # 每篇最多 4 句，句子才分散
random.shuffle(out); out = out[:N]
(DIR / "corpus.txt").write_text("\n".join(out)); print("句子", len(out), "平均字數", sum(len(s.split()) for s in out) // len(out))
