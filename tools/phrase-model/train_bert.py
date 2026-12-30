#!/usr/bin/env python3
"""用預訓練語言模型逐字判斷「這個字是不是片語的一部分」（BIO 標記），取代手工特徵的決策樹。

  dist/phrase-model/venv-nn/bin/python tools/phrase-model/train_bert.py            # 訓練並用考卷考試
  dist/phrase-model/venv-nn/bin/python tools/phrase-model/train_bert.py eval=1     # 只載入存好的模型考試

訓練資料：haiku_discover3.json（主）、haiku_discover2.json、內建片語在例句裡的真實用法（Haiku 標 y 的）；
門檻在「留出的訓練句子」上選，考卷完全不參與，只考一次。
輸出：dist/phrase-model/bert/（模型）、bert-results.json
"""
import json, random, re, sys, time
from pathlib import Path
import numpy as np, torch
from transformers import AutoModelForTokenClassification, AutoTokenizer

DIR = Path(__file__).resolve().parents[2] / "dist/phrase-model"
ARG = {a.split("=")[0]: a.split("=")[1] for a in sys.argv[1:] if "=" in a}
BASE = ARG.get("base", "distilbert-base-cased")   # 小模型：base=google/bert_uncased_L-4_H-256_A-4
OUTM = DIR / ("bert" if "base" not in ARG else "bert-" + BASE.split("/")[-1]) if "tag" not in ARG else DIR / ("bert-" + ARG["tag"])   # tag=：多組實驗各存各的
SEED = int(ARG.get("seed", 7)); random.seed(SEED); torch.manual_seed(SEED)
dev = "mps" if torch.backends.mps.is_available() else "cpu"

WORD = re.compile(r"(?:[^\W\d_]|['’])+|[,;:.!?]")
def words(s): return WORD.findall(s)
def low(ws): return [w.lower().replace("’", "'") for w in ws]
def find(ws, ph):
    g = low(words(ph))
    for k in range(len(ws) - len(g) + 1):
        if ws[k:k + len(g)] == g: return k, k + len(g)

# ---- 資料
FW = set("in on at to for with from by of about as into onto over under up down out off away back through across against between among after before during than that whether along around behind beyond toward towards upon within without".split())
BOILER = ("appeared first on", "first appeared on", "read more", "click here", "sign up for")
def news_ok(ph):
    w = low(words(ph))
    return 2 <= len(w) <= 4 and any(x in FW for x in w[1:]) and not any(b in " ".join(w) for b in BOILER)

LEVEL_TEST = set(x["text"] for x in json.load(open(DIR / "level-test.json"))) if (DIR / "level-test.json").exists() else set()

def load_clean():
    """data=clean：只用同一套標準清理過的 5000 句（clean5000.json，沒片語的句子也當反例）"""
    data = {s: set(phs) for s, phs in json.load(open(DIR / "clean5000.json")).items()}
    if ARG.get("data") == "clean2" and (DIR / "clean-round2.json").exists():   # 再加第二輪（模型 B 篩過、Opus 盲標的 1639 句）
        for s, phs in json.load(open(DIR / "clean-round2.json")).items(): data.setdefault(s, set()).update(phs)
    for s in list(data):
        if s in LEVEL_TEST: del data[s]
    return data

def load_haiku():
    if ARG.get("data") in ("clean", "clean2"): return load_clean()
    data = {}
    keep = lambda ph: 2 <= len(words(ph)) <= 5 and not any(c in ",;:.!?" for c in ph)
    for name in ("haiku_discover4.json", "haiku_discover3.json", "haiku_discover2.json"):
        f = DIR / name
        if not f.exists(): continue
        news = name == "haiku_discover4.json" and ARG.get("news_filter", "1") == "1"   # 新聞標得比較鬆：只留 2～4 字、含介系詞／助詞的固定結構，丟掉網站字尾
        for s, phs in json.load(open(f)).items():
            data.setdefault(s, set()).update(p for p in phs if keep(p) and (not news or news_ok(p)))
    cands = json.load(open(DIR / "candidates.json")); hk = json.load(open(DIR / "haiku.json"))
    test_ids = set(json.load(open(DIR / "test_ids.json"))) | set(json.load(open(DIR / "test2_ids.json")))
    for c in cands:
        if c["id"] in test_ids or hk.get(c["id"]) != "y": continue
        data.setdefault(c["sentence"], set()).add(" ".join(c["tokens"][c["start"]:c["end"]]))
    for s in list(data):
        if s in LEVEL_TEST: del data[s]   # 分級測試題不進訓練
    return data

def encode(tok, sents, spans_list=None, maxlen=96):
    ws_list = [words(s) for s in sents]
    enc = tok(ws_list, is_split_into_words=True, truncation=True, max_length=maxlen, padding=True, return_tensors="pt")
    labels = None
    if spans_list is not None:
        labels = torch.full(enc["input_ids"].shape, -100)
        for i, (ws, spans) in enumerate(zip(ws_list, spans_list)):
            lab = [0] * len(ws)
            for a, b in spans:
                lab[a] = 1
                for k in range(a + 1, b): lab[k] = 2
            prev = None
            for j, wid in enumerate(enc.word_ids(i)):
                if wid is not None and wid != prev: labels[i, j] = lab[wid]
                prev = wid
    return ws_list, enc, labels

def predict(model, tok, sents, bs=64):
    """每句回傳 [(start,end,score)]：B 開頭、接 I，分數用平均機率"""
    out = []
    model.eval()
    for i in range(0, len(sents), bs):
        chunk = sents[i:i + bs]
        ws_list, enc, _ = encode(tok, chunk)
        with torch.no_grad():
            p = torch.softmax(model(**{k: v.to(dev) for k, v in enc.items()}).logits, -1).cpu().numpy()
        for b, ws in enumerate(ws_list):
            wp = np.zeros((len(ws), 3)); wp[:, 0] = 1; prev = None
            for j, wid in enumerate(enc.word_ids(b)):
                if wid is not None and wid != prev and wid < len(ws): wp[wid] = p[b, j]
                prev = wid
            spans, k = [], 0
            while k < len(ws):
                if wp[k, 1] > max(wp[k, 0], wp[k, 2]) * 0.5 and wp[k, 1] > 0.1:
                    e = k + 1
                    while e < len(ws) and wp[e, 2] > wp[e, 0]: e += 1
                    if e - k >= 2: spans.append((k, e, float(np.mean([wp[k, 1]] + [wp[x, 2] for x in range(k + 1, e)]))))
                    k = e
                else: k += 1
            out.append(spans)
    return out

def iou(a, b):
    inter = max(0, min(a[1], b[1]) - max(a[0], b[0])); return inter / (max(a[1], b[1]) - min(a[0], b[0]))

def score(preds, golds, thr):
    tp = fp = fn = 0
    for ps, gs in zip(preds, golds):
        kept = [p for p in ps if p[2] >= thr]; used = set()
        for p in kept:
            m = next((k for k, g in enumerate(gs) if k not in used and iou(p, g) >= 0.5), None)
            if m is None: fp += 1
            else: tp += 1; used.add(m)
        fn += len(gs) - len(used)
    pr, rc = tp / max(1, tp + fp), tp / max(1, tp + fn)
    return pr, rc, 2 * pr * rc / max(1e-9, pr + rc), tp, fp, fn

# ---- 訓練
tok = AutoTokenizer.from_pretrained(OUTM if "eval" in ARG else BASE)   # 只考試時一定用模型自己的分詞器，否則字全對不上、成績會變 0
data = load_haiku()
sents = list(data); random.shuffle(sents)
spans_of = {}
for s in sents:
    ws = low(words(s)); sp = []
    for ph in data[s]:
        r = find(ws, ph)
        if r: sp.append(r)
    spans_of[s] = sp
ndev = max(300, len(sents) // 20)
dev_s, train_s = sents[:ndev], sents[ndev:]
if "tiny" in ARG: dev_s, train_s = dev_s[:100], train_s[:300]   # 冒煙測試用：幾十秒跑完整條流程
print(f"{len(train_s)} 句訓練、{ndev} 句留出；有片語的句子 {sum(1 for s in train_s if spans_of[s])}，片語 {sum(len(spans_of[s]) for s in train_s)} 個", flush=True)

if "eval" in ARG:
    model = AutoModelForTokenClassification.from_pretrained(OUTM).to(dev)
else:
    model = AutoModelForTokenClassification.from_pretrained(BASE, num_labels=3).to(dev)
    EPOCHS, BS = int(ARG.get("epochs", 3)), 16
    opt = torch.optim.AdamW(model.parameters(), lr=5e-5, weight_decay=0.01)
    steps = EPOCHS * (len(train_s) // BS); sched = torch.optim.lr_scheduler.LinearLR(opt, 1.0, 0.05, steps)
    weight = torch.tensor([1.0, 3.0, 3.0]).to(dev)   # 正例稀少，加重
    t0 = time.time(); step = 0
    for ep in range(EPOCHS):
        random.shuffle(train_s); model.train()
        for i in range(0, len(train_s) - BS + 1, BS):
            b = train_s[i:i + BS]
            _, enc, lab = encode(tok, b, [spans_of[s] for s in b])
            logits = model(**{k: v.to(dev) for k, v in enc.items()}).logits
            loss = torch.nn.functional.cross_entropy(logits.view(-1, 3), lab.to(dev).view(-1), weight=weight, ignore_index=-100)
            loss.backward(); torch.nn.utils.clip_grad_norm_(model.parameters(), 1.0); opt.step(); sched.step(); opt.zero_grad(); step += 1
            if step % 100 == 0: print(f"epoch {ep+1} step {step}/{steps} loss {loss.item():.3f}  {time.time()-t0:.0f}s", flush=True)
        model.save_pretrained(OUTM); tok.save_pretrained(OUTM)

# ---- 門檻：在留出的 Haiku 句子上選（不看考卷）
dev_pred = predict(model, tok, dev_s)
dev_gold = [spans_of[s] for s in dev_s]
best = max(((score(dev_pred, [[(a, b, 1) for a, b in g] for g in dev_gold], t)[2], t) for t in np.arange(0.2, 0.95, 0.05)))
thr = float(best[1]); print(f"留出句子上的最佳門檻 {thr:.2f}（F1 {best[0]:.2f}，只代表跟 Haiku 的一致度）")

# ---- 考卷（只考一次）
known = {p["phraseKey"].lower() for p in json.load(open(DIR.parents[1] / "ios/JuanGo/phrases.json"))}
res = {}
tot = Counter = None
for path in sorted(DIR.glob("exam-set-*.json")):
    d = json.load(open(path)); ss = [x["text"] for x in d["sentences"]]
    preds = predict(model, tok, ss)
    golds, kn = [], []
    for x in d["sentences"]:
        ws = low(words(x["text"])); g = []
        for sp in x["spans"]:
            r = find(ws, sp["surface"])
            if r: g.append((r[0], r[1], 1)); kn.append(sp["key"].lower() in known)
        golds.append(g)
    res[path.stem] = (preds, golds, kn)
allp = [p for v in res.values() for p in v[0]]; allg = [g for v in res.values() for g in v[1]]
print(f"\n{'門檻':>5} 精準率 召回率  F1   抓到/標出/答案")
for t in (thr, 0.3, 0.5, 0.7):
    pr, rc, f1, tp, fp, fn = score(allp, allg, t)
    print(f"{t:>5.2f}  {pr:.0%}   {rc:.0%}   {f1:.2f}   {tp}/{tp+fp}/{tp+fn}" + ("   ← 留出句子選的" if t == thr else ""))
# 清單外的片語認出率
tp = tot_u = 0
for preds, golds, kn in res.values():
    k = 0
    for ps, gs in zip(preds, golds):
        kept = [p for p in ps if p[2] >= thr]
        for g in gs:
            if not kn[k]:
                tot_u += 1; tp += any(iou(p, g) >= 0.5 for p in kept)
            k += 1
print(f"內建清單沒有的片語：{tot_u} 個，模型認出 {tp} 個（{tp/max(1,tot_u):.0%}）")
if "eval" not in ARG: json.dump({"thr": thr}, open(DIR / "bert-results.json", "w"))

# ---- 你親手標的清單外題目（discover-labels.json，一般例句）：模型標出的位置和你的 Y/N 一致嗎
if "human" in ARG:
    labs = json.load(open(DIR / "discover-labels.json")); meta = json.load(open(DIR / "apple/pool-meta.json"))
    tp = fp = fn = tn = 0; wrong = []
    for cid, v in labs.items():
        if v not in ("y", "n") or cid not in meta: continue
        s = meta[cid]["s"]; a, b = s.index("[["), s.index("]]")
        text = s.replace("[[", "").replace("]]", "")
        i = len(words(text[:a])); j = i + len(words(s[a + 2:b]))
        ps = [p for p in predict(model, tok, [text])[0] if p[2] >= thr]
        hit = any(iou((i, j), p) >= (0.99 if 'exact' in ARG else 0.5) for p in ps)
        near = [' '.join(words(text)[p[0]:p[1]]) for p in ps if iou((i, j), p) >= 0.5 and iou((i, j), p) < 0.99]
        if near and v == 'n': print('   模型標的是範圍不同的版本：', near, '←你標 N 的', meta[cid]['span'])
        if v == "y" and hit: tp += 1
        elif v == "y": fn += 1; wrong.append(("漏", meta[cid]["span"]))
        elif hit: fp += 1; wrong.append(("多標", meta[cid]["span"]))
        else: tn += 1
    print(f"\n你標的一般句子 {tp+fp+fn+tn} 題：你說是的 {tp+fn} 個，模型抓到 {tp}；你說不是的 {fp+tn} 個，模型誤標 {fp}")
    print(f"  精準率 {tp/max(1,tp+fp):.0%}（標出的有多少是你認可的）、召回率 {tp/max(1,tp+fn):.0%}")
    print("  出錯的：", wrong)

# ---- 在這台 Mac 上對 App 全部例句標片語（label_all=1），結果當資料放進 App，App 不用跑模型
if "label_all" in ARG:
    ws_all = json.load(open(DIR.parents[1] / "ios/JuanGo/words.json"))
    sents_all = list(dict.fromkeys(w[k] for w in ws_all for k in ("ex", "ex2") if w.get(k)))
    out = {}; t0 = time.time()
    for i in range(0, len(sents_all), 256):
        chunk = sents_all[i:i + 256]
        for s, ps in zip(chunk, predict(model, tok, chunk)):
            ms = list(WORD.finditer(s)); got = []
            for a, b, sc in ps:
                if sc >= thr and b <= len(ms): got.append({"text": s[ms[a].start():ms[b - 1].end()], "start": ms[a].start(), "end": ms[b - 1].end(), "score": round(sc, 3)})
            out[s] = got
        if (i // 256) % 10 == 0: print(f"{i}/{len(sents_all)}  {time.time()-t0:.0f}s", flush=True)
    (DIR / "labeled-sentences.json").write_text(json.dumps(out, ensure_ascii=False))
    print("完成", len(out), "句，有片語", sum(1 for v in out.values() if v), "句，共", sum(len(v) for v in out.values()), "個")

# ---- 給 Swift 對照用的標準答案（ref_out=檔名）：同一批句子、Python 的分詞與機率與片語
if "ref_out" in ARG:
    random.seed(11); pool = list(json.load(open(DIR / "labeled-sentences.json")))
    pick = random.sample(pool, 300) + ["She can't help but smile.", "It's a café near Zoë's house.", "Don't rely on 'maybe', please."]
    ref = []
    for s, ps in zip(pick, predict(model, tok, pick)):
        ms = list(WORD.finditer(s))
        ref.append({"s": s, "spans": [{"a": a, "b": b, "score": round(sc, 4), "text": s[ms[a].start():ms[b - 1].end()]} for a, b, sc in ps if sc >= thr and b <= len(ms)]})
    Path(ARG["ref_out"]).write_text(json.dumps({"thr": thr, "items": ref}, ensure_ascii=False)); print("ref", len(ref), "thr", thr)
