#!/usr/bin/env python3
"""從 train_discover.py export_pool 匯出的新候選挑題給標記頁（label_discover.py）。
一半挑模型「拿不準」的（學得最多），一半挑「很有把握」的（量精準率），每句只出一題。
  python3 tools/phrase-model/build_queue.py [題數，預設 300]"""
import json, random, sys
from pathlib import Path
DIR = Path(__file__).resolve().parents[2] / "dist/phrase-model"
n = int(sys.argv[1]) if len(sys.argv) > 1 else 300
meta = json.loads((DIR / "apple/pool-meta.json").read_text())
done = json.loads((DIR / "discover-labels.json").read_text()) if (DIR / "discover-labels.json").exists() else {}
by_sent = {}
for cid, m in meta.items():
    if cid in done: continue
    by_sent.setdefault(cid.split("-")[0], []).append((cid, m))
rng = random.Random(11)
unsure, sure = [], []
for items in by_sent.values():
    cid, m = rng.choice(items)
    if m["span"].count(" ") < 1: continue
    (sure if m["p"] >= 0.3 else unsure if m["p"] >= 0.04 else []).append({"id": cid, "s": m["s"], "p": m["p"]})
rng.shuffle(unsure); rng.shuffle(sure)
q = []
for a, b in zip(unsure[:n // 2], sure[:n // 2]): q += [a, b]
q += unsure[n // 2:n // 2 + max(0, n // 2 - len(sure))]
(DIR / "discover-queue.json").write_text(json.dumps(q, ensure_ascii=False))
print(f"出題 {len(q)} 題（拿不準 {sum(x['p'] < .3 for x in q)}、有把握 {sum(x['p'] >= .3 for x in q)}）")
