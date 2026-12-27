#!/usr/bin/env python3
"""規則 v2 的訓練與考試。  venv-nn/bin/python tools/phrase-model/v2_train.py tag=v2a base=bert-clean-ft epochs=3
  參數：base= 起點模型資料夾；src=clean5000,round2,app,news 用哪些來源；pos=2 片語字加權；seed=；bs=；lr=；exam=1 才考考卷；eval=1 只考試；miss=1 列開發測試集的漏標、多標
模型存 dist/phrase-model/bert-<tag>，成績附加到 v2/results.jsonl。解碼規則和 App（PhraseTagger.swift）相同。"""
import json, random, re, sys, time
from pathlib import Path
import numpy as np, torch
from transformers import AutoModelForTokenClassification, AutoTokenizer
DIR = Path(__file__).resolve().parents[2] / "dist/phrase-model"; V2 = DIR / "v2"
ARG = dict(a.split("=", 1) for a in sys.argv[1:] if "=" in a)
TAG = ARG["tag"]; OUTM = DIR / f"bert-{TAG}"; SEED = int(ARG.get("seed", 7)); random.seed(SEED); torch.manual_seed(SEED)
dev = "mps" if torch.backends.mps.is_available() else "cpu"
WORD = re.compile(r"(?:[^\W\d_]|['’])+|[,;:.!?]")
low = lambda ws: [w.lower().replace("’", "'") for w in ws]
def iou(a, b): return max(0, min(a[1], b[1]) - max(a[0], b[0])) / (max(a[1], b[1]) - min(a[0], b[0]))
def decode(wp):
    spans, k = [], 0
    while k < len(wp):
        if wp[k][1] > max(wp[k][0], wp[k][2]) * 0.5 and wp[k][1] > 0.1:
            e = k + 1
            while e < len(wp) and wp[e][2] > wp[e][0]: e += 1
            if e - k >= 2: spans.append((k, e, float(np.mean([wp[k][1]] + [wp[x][2] for x in range(k + 1, e)]))))
            k = e
        else: k += 1
    return spans
def probs(model, tok, sents, bs=64):
    out = []; model.eval()
    for i in range(0, len(sents), bs):
        ws_list = [WORD.findall(s) for s in sents[i:i + bs]]
        enc = tok(ws_list, is_split_into_words=True, truncation=True, max_length=96, padding=True, return_tensors="pt")
        with torch.no_grad(): p = torch.softmax(model(**{k: v.to(dev) for k, v in enc.items()}).logits.float(), -1).cpu().numpy()
        for b, ws in enumerate(ws_list):
            wp = np.zeros((len(ws), 3)); wp[:, 0] = 1; prev = None
            for j, wid in enumerate(enc.word_ids(b)):
                if wid is not None and wid != prev and wid < len(ws): wp[wid] = p[b, j]
                prev = wid
            out.append(wp)
    return out
def score(preds, golds, opt, thr):
    tp = fp = fn = 0
    for ps, gs, os_ in zip(preds, golds, opt):
        used = set()
        for p in (p for p in ps if p[2] >= thr):
            m = next((k for k, g in enumerate(gs) if k not in used and iou(p, g) >= 0.5), None)
            if m is not None: tp += 1; used.add(m)
            elif not any(iou(p, o) >= 0.3 for o in os_): fp += 1
        fn += len(gs) - len(used)
    pr, rc = tp / max(1, tp + fp), tp / max(1, tp + fn)
    return pr, rc, 2 * pr * rc / max(1e-9, pr + rc)
def exam():
    S, G = [], []
    for path in sorted(DIR.glob("exam-set-*.json")):
        for x in json.load(open(path))["sentences"]:
            ws = low(WORD.findall(x["text"])); g = []
            for sp in x["spans"]:
                t = low(WORD.findall(sp["surface"]))
                for a in range(len(ws) - len(t) + 1):
                    if ws[a:a + len(t)] == t: g.append((a, a + len(t))); break
            S.append(x["text"]); G.append(g)
    return S, G
def report(pred_fn, note=""):
    gold = json.load(open(V2 / "dev-gold.json")); rec = {"tag": TAG, "args": ARG, "time": time.strftime("%m/%d %H:%M"), "note": note}
    P = [decode(x) for x in pred_fn([g["s"] for g in gold])]
    for t in (0.4, 0.5, 0.6, 0.7):
        pr, rc, f = score(P, [g["y"] for g in gold], [g["o"] for g in gold], t); rec[f"dev{t}"] = [round(pr, 3), round(rc, 3), round(f, 3)]
        print(f"  dev  門檻 {t}：精準 {pr:.0%} 召回 {rc:.0%} F1 {f:.2f}", flush=True)
    if "miss" in ARG:   # 只列開發測試集的漏標和多標；補資料只看這裡，不看考卷
        for g, ps in zip(gold, P):
            ws = WORD.findall(g["s"]); ps = [p for p in ps if p[2] >= 0.6]; name = lambda x: " ".join(ws[x[0]:x[1]])
            miss = [name(y) for y in g["y"] if not any(iou(p, y) >= 0.5 for p in ps)]
            extra = [name(p) for p in ps if not any(iou(p, y) >= 0.5 for y in g["y"]) and not any(iou(p, o) >= 0.3 for o in g["o"])]
            if miss or extra: print("  漏", miss, "多", extra)
    ex = lambda ps, gs, t: (sum(any(tuple(p[:2]) == tuple(g) for p in ps if p[2] >= t) for g in gs), sum(any(iou(p, g) >= 0.5 for p in ps if p[2] >= t) for g in gs))
    def exact(P, G, t): h = [ex(p, g, t) for p, g in zip(P, G)]; return sum(x[0] for x in h), sum(x[1] for x in h)
    rec["dev_exact0.75"] = exact(P, [g["y"] for g in gold], 0.75); print("  dev  門檻 0.75：抓到的裡面頭尾全對 {}/{}".format(*rec["dev_exact0.75"]), flush=True)
    for no in ("exam2", "exam3", "exam4", "exam5"):   # 第二、三份考卷（v2/exam?-gold.json，訓練前標好；取自沒進過訓練的新聞）。exam2 的錯誤清單看過了，只當參考
        if no not in ARG: continue
        E = json.load(open(V2 / f"{no}-gold.json")); Q = [decode(x) for x in pred_fn([g["s"] for g in E])]
        for part in dict.fromkeys(g["part"] for g in E):
            ix = [i for i, g in enumerate(E) if g["part"] == part]; ps, gs, os_ = [Q[i] for i in ix], [E[i]["y"] for i in ix], [E[i]["o"] for i in ix]
            for t in (0.6, 0.75):
                pr, rc, f = score(ps, gs, os_, t); h = exact(ps, gs, t); rec[f"{no}-{part}{t}"] = [round(pr, 3), round(rc, 3), round(f, 3), *h]
                print(f"  新考卷 {part} 門檻 {t}：精準 {pr:.0%} 召回 {rc:.0%} F1 {f:.2f}，頭尾全對 {h[0]}/{h[1]}", flush=True)
    if "exam" in ARG:
        S, G = exam(); P = [decode(x) for x in pred_fn(S)]
        for t in (0.4, 0.5, 0.6, 0.7, 0.75):
            pr, rc, f = score(P, G, [[]] * len(G), t); rec[f"exam{t}"] = [round(pr, 3), round(rc, 3), round(f, 3)]
            print(f"  考卷 門檻 {t}：精準 {pr:.0%} 召回 {rc:.0%} F1 {f:.2f}", flush=True)
        # 分組召回（門檻 0.6）：內建清單沒有的、訓練資料沒標過的
        known = {p["phraseKey"].lower() for p in json.load(open(Path(__file__).resolve().parents[2] / "ios/JuanGo/phrases.json"))}; seen = set(); keys = []
        for r in json.load(open(V2 / ARG.get("seen", "train-v4.json"))):
            ws = low(WORD.findall(r["s"])); seen |= {" ".join(ws[a:b]) for a, b in r["y"]}
        for path in sorted(DIR.glob("exam-set-*.json")):
            for x in json.load(open(path))["sentences"]: keys.append([sp["key"].lower() for sp in x["spans"]])
        for t in (0.6, 0.75):
            grp = {"內建清單有": [0, 0], "內建清單沒有": [0, 0], "訓練標過": [0, 0], "訓練沒標過": [0, 0]}
            for s, ps, gs, ks in zip(S, P, G, keys):
                ws = low(WORD.findall(s)); ps = [p for p in ps if p[2] >= t]; assert len(gs) == len(ks)
                for g, k in zip(gs, ks):
                    hit = any(iou(p, g) >= 0.5 for p in ps)
                    for n in ("內建清單有" if k in known else "內建清單沒有", "訓練標過" if " ".join(ws[g[0]:g[1]]) in seen else "訓練沒標過"): grp[n][0] += hit; grp[n][1] += 1
            print(f"  考卷 分組召回 門檻 {t}：" + "、".join(f"{n} {a}/{b}" for n, (a, b) in grp.items()), flush=True); rec[f"group{t}"] = grp
    open(V2 / "results.jsonl", "a").write(json.dumps(rec, ensure_ascii=False) + "\n")
if __name__ == "__main__":
    if "eval" in ARG:
        tok = AutoTokenizer.from_pretrained(OUTM); model = AutoModelForTokenClassification.from_pretrained(OUTM).to(dev)
        report(lambda s: probs(model, tok, s)); sys.exit()
    B = DIR / ARG["base"] if (DIR / ARG["base"]).exists() else ARG["base"]
    tok = AutoTokenizer.from_pretrained(B); model = AutoModelForTokenClassification.from_pretrained(B, num_labels=3).to(dev)
    srcs = ARG.get("src", "clean5000,round2,app,news,gen").split(","); rows = [r for r in json.load(open(V2 / ARG.get("data", "train-v2.json"))) if r["src"] in srcs]
    if "tiny" in ARG: rows = rows[:400]
    def enc_row(r):
        ws = WORD.findall(r["s"]); e = tok(ws, is_split_into_words=True, truncation=True, max_length=96); lab = [0] * len(ws)
        for i in r["m"]: lab[i] = -100
        for a, b in r["y"]: lab[a:b] = [1] + [2] * (b - a - 1)
        for d in r.get("d", []):   # 隔開的片語（第 9 輪）：第一個字 B、其餘 I，中間照舊
            for k, i in enumerate(d): lab[i] = 1 if k == 0 else 2
        L, prev = [], None
        for wid in e.word_ids(): L.append(lab[wid] if wid is not None and wid != prev else -100); prev = wid
        return e["input_ids"], L
    data = [enc_row(r) for r in rows]; BS, EP = int(ARG.get("bs", 32)), int(ARG.get("epochs", 3))
    print(f"{TAG}：{len(rows)} 句，片語 {sum(len(r['y']) for r in rows)} 個，起點 {ARG['base']}，{EP} 輪", flush=True)
    opt = torch.optim.AdamW(model.parameters(), lr=float(ARG.get("lr", 5e-5)), weight_decay=0.01); steps = EP * (len(data) // BS)
    warm = max(1, steps // 20); sched = torch.optim.lr_scheduler.LambdaLR(opt, lambda s: min(1, (s + 1) / warm) * max(0.03, 1 - s / steps))
    w = torch.tensor([1.0, float(ARG.get("pos", 2)), float(ARG.get("pos", 2))]).to(dev); t0 = time.time(); step = 0
    for ep in range(EP):
        model.train(); idx = list(range(len(data))); random.shuffle(idx); batches = []
        for i in range(0, len(idx), BS * 40):   # 長度相近的放一批，少補白、跑得快
            ch = sorted(idx[i:i + BS * 40], key=lambda j: len(data[j][0])); batches += [ch[k:k + BS] for k in range(0, len(ch) - BS + 1, BS)]
        random.shuffle(batches); tot = 0
        for b in batches:
            n = -(-max(len(data[j][0]) for j in b) // 16) * 16   # 補到 16 的倍數，MPS 不用一直重編
            ids = torch.tensor([data[j][0] + [0] * (n - len(data[j][0])) for j in b]); lab = torch.tensor([data[j][1] + [-100] * (n - len(data[j][1])) for j in b])
            logits = model(input_ids=ids.to(dev), attention_mask=(ids != 0).long().to(dev)).logits
            loss = torch.nn.functional.cross_entropy(logits.view(-1, 3), lab.to(dev).view(-1), weight=w, ignore_index=-100, label_smoothing=float(ARG.get("ls", 0)))
            loss.backward(); torch.nn.utils.clip_grad_norm_(model.parameters(), 1.0); opt.step(); sched.step(); opt.zero_grad(); step += 1
            if step % 200 == 0: print(f"  輪 {ep+1} 步 {step}/{steps} loss {loss.item():.3f} {time.time()-t0:.0f}s", flush=True)
    model.save_pretrained(OUTM); tok.save_pretrained(OUTM); print(f"訓練 {time.time()-t0:.0f}s")
    report(lambda s: probs(model, tok, s))
