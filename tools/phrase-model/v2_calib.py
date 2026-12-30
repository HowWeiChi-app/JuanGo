#!/usr/bin/env python3
"""合併幾個模型的權重，並調分類頭的偏移（B、I 的分數減 d），用開發測試集看精準／召回的取捨。不看考卷。
  venv-nn/bin/python tools/phrase-model/v2_calib.py tag=x models=v2b,v3a          # 每個模型和平均權重各列一條曲線
  … save=名稱 pick=0.8     # 把平均權重＋偏移 0.8 存成 bert-<名稱>（App 端不用改）"""
from v2_train import *
names = ARG["models"].split(","); tok = AutoTokenizer.from_pretrained(DIR / f"bert-{names[0]}")
load = lambda n: AutoModelForTokenClassification.from_pretrained(DIR / f"bert-{n}")
ms = {n: load(n) for n in names}
if len(names) > 1:
    avg = load(names[0]); sd = {k: (sum(m.state_dict()[k].float() for m in ms.values()) / len(ms)).to(v.dtype) if v.is_floating_point() else v for k, v in avg.state_dict().items()}
    avg.load_state_dict(sd); ms["+".join(names)] = avg
gold = json.load(open(V2 / "dev-gold.json"))
def shift(P, d):   # 對機率做偏移＝對 logit 減 d
    out = []
    for wp in P: q = wp.copy(); q[:, 1:] *= np.exp(-d); out.append(q / q.sum(1, keepdims=True))
    return out
if "save" in ARG:
    m = list(ms.values())[-1]
    with torch.no_grad(): m.classifier.bias[1:] -= float(ARG["pick"])
    m.save_pretrained(DIR / f"bert-{ARG['save']}"); tok.save_pretrained(DIR / f"bert-{ARG['save']}"); print("存好", ARG["save"]); sys.exit()
for n, m in ms.items():
    P = probs(m.to(dev), tok, [g["s"] for g in gold]); print(n)
    for d in (0, .5, 1, 1.5, 2, 2.5, 3):
        pr, rc, f = score([decode(x) for x in shift(P, d)], [g["y"] for g in gold], [g["o"] for g in gold], 0.6); print(f"  偏移 {d}：精準 {pr:.0%} 召回 {rc:.0%} F1 {f:.2f}")
        pr, rc, f = score([decode(x) for x in shift(P, d)], [g["y"] for g in gold], [g["o"] for g in gold], 0.75); print(f"            門檻 0.75：精準 {pr:.0%} 召回 {rc:.0%} F1 {f:.2f}")
