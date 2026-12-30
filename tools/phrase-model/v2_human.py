#!/usr/bin/env python3
"""用使用者親手標的題目對照模型（discover-labels.json 的 Y／N）。venv-nn/bin/python tools/phrase-model/v2_human.py tag=v3a-c15,clean-ft"""
import sys; tags = [a for a in sys.argv if a.startswith("tag=")][0][4:].split(","); sys.argv = ["x", "tag=" + tags[0]]
from v2_train import *
t = {x["id"]: x["text"] for x in json.load(open(DIR / "level-test.json"))}; L = json.load(open(DIR / "discover-labels.json"))
for n in tags:
    tok = AutoTokenizer.from_pretrained(DIR / f"bert-{n}"); m = AutoModelForTokenClassification.from_pretrained(DIR / f"bert-{n}").to(dev); c = {"y": [0, 0], "n": [0, 0]}; bad = []
    for k, v in L.items():
        if v not in "yn": continue
        sid, ph = k.split("|"); ws = low(WORD.findall(t[sid])); g = low(WORD.findall(ph)); a = next((a for a in range(len(ws)) if ws[a:a + len(g)] == g), None)
        if a is None or len(g) < 2: continue
        hit = any(p[2] >= 0.6 and iou(p, (a, a + len(g))) >= (0.5 if v == "y" else 0.99) for p in decode(probs(m, tok, [t[sid]])[0])); c[v][0] += hit; c[v][1] += 1
        if hit != (v == "y"): bad.append(v + ":" + ph)
    print(f"{n}：你說是的 {c['y'][1]} 個，抓到 {c['y'][0]}；你說不是的 {c['n'][1]} 個，誤標 {c['n'][0]}", bad)
