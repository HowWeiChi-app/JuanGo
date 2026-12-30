#!/usr/bin/env python3
"""規則 v2 第二步：把類型判斷套回所有句子 → dist/phrase-model/v2/train-v2.json（[{s, src, y:[[起,迄]], m:[[起,迄]]}]，m＝不計分）
另抽 dev 句（v2/dev-raw.json，不進訓練），之後逐句人工標。
  python3 tools/phrase-model/v2_build.py"""
import json, random, re, sys
from collections import Counter
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from v2_rules import *
DIR = Path(__file__).resolve().parents[2] / "dist/phrase-model"; V2 = DIR / "v2"
WORD = re.compile(r"(?:[^\W\d_]|['’])+|[,;:.!?]")
W = lambda s: [w.lower().replace("’", "'") for w in WORD.findall(s)]
POSS = S("a,an,the,my,your,his,her,its,our,their,one's")
LEM = {}
for base, fs in {"take":"takes took taken taking","make":"makes made making","give":"gives gave given giving","get":"gets got gotten getting","go":"goes went gone going","come":"comes came coming","keep":"keeps kept keeping","have":"has had having","put":"puts putting","set":"sets setting","fall":"falls fell fallen falling","lose":"loses lost losing","catch":"catches caught catching","pay":"pays paid paying","run":"runs ran running","bring":"brings brought bringing","bear":"bears bore bearing","play":"plays played playing","do":"does did done doing","stand":"stands stood standing","live":"lives lived living","cut":"cuts cutting","break":"breaks broke broken breaking","burst":"bursts bursting","drop":"drops dropped dropping","hold":"holds held holding","lead":"leads led leading","let":"lets letting","pull":"pulls pulled pulling","save":"saves saved saving","see":"sees saw seen seeing","speak":"speaks spoke spoken speaking","stick":"sticks stuck sticking","throw":"throws threw thrown throwing","turn":"turns turned turning","use":"uses used using","watch":"watches watched watching","work":"works worked working","shed":"sheds shedding","cast":"casts casting","lay":"lays laid laying","pave":"paves paved paving","look":"looks looked looking","feel":"feels felt feeling","think":"thinks thought thinking","stay":"stays stayed staying","spread":"spreads spreading","follow":"follows followed following","jump":"jumps jumped jumping","cross":"crosses crossed crossing","face":"faces faced facing","ring":"rings rang ringing","hit":"hits hitting","learn":"learns learned learning","pass":"passes passed passing","gain":"gains gained gaining","find":"finds found finding","capture":"captures captured capturing","fire":"fires fired firing"}.items():
    for f in fs.split(): LEM[f] = base
lem = lambda w: LEM.get(w, w)
IDX = {}
SRCL = [(p, True) for p in IDIOM if p not in IDIOM_N]
for ph in json.load(open(DIR.parents[1] / "ios/JuanGo/phrases.json")):
    for f in [ph["phraseKey"]] + [x["formKey"] for x in ph["forms"] if x["kind"] != "separated_pronoun"]:
        if f not in IDIOM_N: SRCL.append((f.lower(), True))
for p, _ in SRCL:
    g = p.split(); IDX.setdefault(lem(g[0]), set()).add((tuple(g), "m" if p in IDIOM_M else "y"))
VERB1 = set(LEM.values())
def idioms(ws, tail_prep):
    out = []
    for i, w in enumerate(ws):
        for g, v in IDX.get(lem(w), ()):
            k, ok = i, True
            for q, t in enumerate(g):
                if t == "~":
                    if k < len(ws) and q + 1 < len(g) and ws[k] != g[q + 1]: k += 1
                    continue
                if k >= len(ws) or not (ws[k] in POSS if t == "@" else ws[k] == t or (q == 0 and t in VERB1 and lem(ws[k]) == t)): ok = False; break
                k += 1
            if ok and k - i >= 2: out.append((i, k, v))
    # find it hard to、make it possible to
        if lem(w) in ("make",) or w in ("find", "finds", "found", "finding", "think", "consider", "considered"):
            if i + 3 < len(ws) and ws[i + 1] == "it" and ws[i + 3] == "to": out.append((i, i + 4, "y"))
        if w == "as" and i + 2 < len(ws) and ws[i + 2] == "as" and ws[i + 1] not in ("far", "long", "soon", "well", "much", "many"): out.append((i, i + 3, "m"))
        if w == "too" and i + 2 < len(ws) and ws[i + 2] == "to": out.append((i, i + 3, "m"))
    return out
BE = S("am,is,are,was,were,be,been,being")
QN = S("lot,number,series,handful,couple,variety,bit,range,array,collection,host,suite,string,wealth,slew,flurry,fan,majority,fraction,ton,amount")   # a big fan of、a whole suite of：整串一起標
def edges(ws, a, b):
    """統一頭尾：去掉開頭的 be（was grateful for → grateful for）；數量詞往前含冠詞、一個形容詞和 quite"""
    if ws[a] in BE and b - a >= 3 and ws[a + 1] not in ("to", "it", "that"): a += 1
    if b - a <= 3 and ws[b - 1] == "of" and ws[b - 2] in QN:
        n = b - 2
        for k in (n - 1, n - 2):
            if 0 <= k < a and ws[k] in ("a", "an") and all(w.isalpha() for w in ws[k:n]): a = k; break
        if a and ws[a] in ("a", "an") and ws[a - 1] == "quite": a -= 1
    return a, b
def quants(ws):
    """a fan of、a suite of 這類規則表沒有的數量詞：前面一定要有 a／an（中間最多一個形容詞）"""
    for i in range(len(ws) - 2):
        if ws[i] in ("a", "an"):
            for n in (i + 1, i + 2):
                if n + 1 < len(ws) and ws[n] in QN and ws[n + 1] == "of" and all(w.isalpha() for w in ws[i:n]): yield i, n + 2; break
if __name__ == "__main__":
    types = json.load(open(V2 / "types.json"))
    old = {**json.load(open(DIR / "clean-round2.json")), **json.load(open(DIR / "clean5000.json"))}
    weak = {}
    for f in ("haiku_discover4.json", "haiku_discover3.json", "haiku_discover2.json"): weak.update(json.load(open(DIR / f)))
    for s, v in json.load(open(DIR / "labeled-sentences.json")).items(): weak.setdefault(s, []).extend([x["text"] for x in v]) if isinstance(v, list) else None
    def locate(ws, phs):
        r = []
        for ph in phs:
            g = W(ph)
            for a in range(len(ws) - len(g) + 1):
                if g and ws[a:a + len(g)] == g: r.append((a, a + len(g))); break
        return r
    rows = []; n = 0
    import glob
    for f in sorted(glob.glob(str(V2 / "cand-*.json"))):
        for r in json.load(open(f)):
            ws = W(r["s"]); Y, M, N = [], [], []
            for a, b, v in idioms(ws, None): (Y if v == "y" else M).append((a, b))
            for k, a, b in r["c"]:
                v = judge(k, types.get(k, [1])[0])
                if v == "y" and k[:3] in ("vn|", "vnp") and b - a > (5 if k[:3] == "vnp" else 4): v = "n"   # 中間塞太多字就是自由搭配
                if k.startswith("vto") and k == "vto|use to" and ws[a] != "used": v = "n"
                {"y": Y, "n": N, "?": M}[v].append((a, b))
            if r["s"] in old:
                for a, b in locate(ws, old[r["s"]]):
                    if (a, b) in N and not any(x in ws[a:b] for x in ("up", "off")): M.append((a, b))   # 新規則說不是、舊標註說是：不計分
                    else: Y.append((a, b))
            else:
                M += [(a, b) for a, b in locate(ws, weak.get(r["s"], [])) if (a, b) not in N and 2 <= b - a <= 5 and ws[b - 1] not in ("that", "the", "a", "an") and not (ws[b - 1] == "of" and b - a == 2) and ws[a] not in ("want", "wants", "wanted", "need", "needs", "try", "tries", "tried", "trying", "like", "likes", "have", "has", "had")]   # 弱標註只留 2～5 字、不以 that／冠詞結尾的
            Y = [edges(ws, a, b) for a, b in Y] + [edges(ws, a, b) for a, b in quants(ws)]
            if "t" in r: a, b = r["t"]; Y = [x for x in Y if x[1] <= a or x[0] >= b] + [(a, b)]   # 造句：指定的片語一定標
            if r.get("neg"):   # 自己寫的反例：這一段明確不是片語（不是不計分）
                g = W(r["neg"]); a = next(a for a in range(len(ws)) if ws[a:a + len(g)] == g); Y = [x for x in Y if x[1] <= a or x[0] >= a + len(g)]; M = [x for x in M if x[1] <= a or x[0] >= a + len(g)]
            # 重疊時長的優先；結尾不能是冠詞／代名詞
            Y = [s for s in set(Y) if not any(x in ",;:.!?" for x in ws[s[0]:s[1]]) and ws[s[1] - 1] not in ("a", "an", "the", "his", "her", "their", "its", "my", "your", "our") and s[1] - s[0] <= 7]
            keep = []
            for s in sorted(Y, key=lambda s: (-(s[1] - s[0]), s[0])):
                if not any(s[0] < t[1] and t[0] < s[1] for t in keep): keep.append(s)
            cov = {i for a, b in keep for i in range(a, b)}
            rows.append({"s": r["s"], "src": r["src"], "y": sorted(keep), "m": sorted({i for a, b in M for i in range(a, b)} - cov), "n": sorted(set(map(tuple, N)))})   # n：明確判「不是」的位置，過濾時不可改回不計分
    rng = random.Random(41); rng.shuffle(rows)
    if (V2 / "dev-raw.json").exists(): dev = json.load(open(V2 / "dev-raw.json"))   # 開發測試集固定，資料怎麼加都不變
    else:
        dev = [r for r in rows if r["src"] == "news"][:70] + [r for r in rows if r["src"] in ("app", "clean5000", "round2") and 10 <= len(r["s"].split())][:110]
    ds = {r["s"] for r in dev}
    if not (V2 / "dev-raw.json").exists(): json.dump(dev, open(V2 / "dev-raw.json", "w"), ensure_ascii=False)
    rows = [r for r in rows if r["s"] not in ds]
    json.dump(rows, open(V2 / (sys.argv[1] if len(sys.argv) > 1 else "train-v2.json"), "w"), ensure_ascii=False)
    for src in ("clean5000", "round2", "app", "news", "gen"):
        q = [r for r in rows if r["src"] == src]
        if q: print(src, len(q), "句，有片語", f"{sum(bool(r['y']) for r in q)/len(q):.0%}", "片語", sum(len(r["y"]) for r in q), "不計分字", f"{sum(len(r['m']) for r in q)/sum(len(W(r['s'])) for r in q):.0%}")
    for r in rng.sample([r for r in rows if r["src"] in ("news", "app")], 45):
        ws = WORD.findall(r["s"]); st = {a for a, b in r["y"]}; en = {b - 1 for a, b in r["y"]}
        print("·", " ".join(("[" if i in st else "") + ("_" + w if i in r["m"] else w) + ("]" if i in en else "") for i, w in enumerate(ws)))
