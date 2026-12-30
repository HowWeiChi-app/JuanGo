#!/usr/bin/env python3
"""規則 v2 第一步：用句法（spaCy）從語料抽候選片語，依詞形歸併成「類型」，之後一個類型只判一次。
  venv-spacy/bin/python tools/phrase-model/v2_types.py shard=0/2      # 剖析語料（可分路）
  venv-spacy/bin/python tools/phrase-model/v2_types.py merge=2        # 合併並印出各類型數量
輸出 dist/phrase-model/v2/cand-<n>.json：[{"s":句子,"src":來源,"c":[[類型,起,迄],...]}]，types.json：類型 → 次數與例子。
考卷和 level-test 的句子一律排除。"""
import json, random, re, sys
from collections import Counter, defaultdict
from pathlib import Path
DIR = Path(__file__).resolve().parents[2] / "dist/phrase-model"; ROOT = Path(__file__).resolve().parents[2]
V2 = DIR / "v2"
ARG = {a.split("=")[0]: a.split("=")[1] for a in sys.argv[1:] if "=" in a}
WORD = re.compile(r"(?:[^\W\d_]|['’])+|[,;:.!?]")   # 和 train_bert.py 相同

def corpus():
    ban = {x["text"] for x in json.load(open(DIR / "level-test.json"))}
    for p in DIR.glob("exam-set-*.json"): ban |= {x["text"] for x in json.load(open(p))["sentences"]}
    for p in V2.glob("exam*-gold.json"): ban |= {x["s"] for x in json.load(open(p))}
    out, seen = [], set()
    def add(s, src):
        s = s.strip()
        if s and s not in seen and s not in ban and 4 <= len(s.split()) <= 40: seen.add(s); out.append((s, src))
    for s in json.load(open(DIR / "clean5000.json")): add(s, "clean5000")
    for s in json.load(open(DIR / "clean-round2.json")): add(s, "round2")
    for w in json.load(open(ROOT / "ios/JuanGo/words.json")):
        for k in ("ex", "ex2"): add(w.get(k) or "", "app")
    news = open(DIR / "corpus.txt").read().split("\n"); random.Random(3).shuffle(news)
    for s in news[:int(ARG.get("news", 14000))]: add(s, "news")
    return out

def cands(doc, starts):
    """回傳 [(類型, 起字, 迄字)]，位置是 WORD 切出來的字序"""
    def wi(t): return starts.get(t.idx)
    res = {}
    def add(key, a, b):   # a、b 是 spaCy token（含頭含尾）
        i, j = wi(a), wi(b)
        if i is None or j is None or j <= i or j - i > 6: return
        res[(key, i, j + 1)] = 1
    lem = lambda t: t.lemma_.lower() if t.pos_ != "PRON" else t.lower_
    n = len(doc)
    for t in doc:
        nx = doc[t.i + 1] if t.i + 1 < n else None
        if nx is None: continue
        if t.pos_ == "VERB" or (t.pos_ == "AUX" and t.lemma_ not in ("be", "have", "do", "will", "can", "may", "shall", "must", "could", "would", "should", "might")):
            v = lem(t); j = t.i + 1; adv = 0
            while j < n and doc[j].pos_ == "ADV" and doc[j].dep_ != "prt" and doc[j].lower_.endswith("ly") and adv < 1: j += 1; adv += 1
            if j < n:
                p = doc[j]
                pas = t.tag_ == "VBN"
                if p.dep_ == "prt" or (p.pos_ in ("ADV", "ADP") and p.lower_ in PART and p.head == t):
                    if j + 1 < n and (doc[j + 1].dep_ in ("prep", "agent") and doc[j + 1].pos_ in ("ADP", "SCONJ") or doc[j + 1].tag_ == "TO" and p.lower_ == "on"): add(f"v3|{v} {p.lower_} {doc[j+1].lower_}", t, doc[j + 1])
                    # on／in／over… 可能是副詞（hold on）也可能是介系詞（held on Monday）：沒有受詞的另列 prt
                    add(f"{'prt' if p.lower_ in AMB and (p.dep_ == 'prt' or not any(c.dep_ in ('pobj', 'pcomp') for c in p.children)) else 'vp'}|{v} {p.lower_}", t, p)
                elif p.dep_ in ("prep", "agent") and p.head == t: add(f"{'pas' if pas else 'v'}|{(t.lower_ if pas else v)} {p.lower_}", t, p)
                elif p.lower_ == "to" and p.dep_ == "aux" and p.head.head == t: add(f"{'pasto' if pas else 'vto'}|{(t.lower_ if pas else v)} to", t, p)
            # 動詞＋名詞（＋介系詞／to）：take part in、make a decision、play a big role in
            for o in t.children:
                if o.i > t.i and o.dep_ in ("dobj", "attr", "oprd", "acomp") and o.i - t.i <= 4 and all(doc[k].head == o or doc[k].head.head == o for k in range(t.i + 1, o.i)):
                    if o.pos_ == "NOUN":
                        add(f"vn|{v} {lem(o)}", t, o)
                        if o.i + 1 < n and doc[o.i + 1].pos_ in ("ADP", "PART", "SCONJ"): add(f"vnp|{v} {lem(o)} {doc[o.i+1].lower_}", t, doc[o.i + 1])
                    elif o.pos_ == "ADJ" and o.i == t.i + 1: add(f"va|{v} {o.lower_}", t, o)
        if t.pos_ in ("ADJ",) and nx.pos_ in ("ADP", "PART", "SCONJ") and (nx.head == t or nx.head.head == t or nx.dep_ in ("prep", "aux")):
            add(f"{'ato' if nx.dep_ == 'aux' else 'a'}|{t.lower_} {nx.lower_}", t, nx)
        if t.pos_ == "NOUN" and nx.pos_ in ("ADP", "PART", "SCONJ") and nx.lower_ not in ("'s", "’s", "'", "’") and (nx.head == t or (nx.dep_ in ("aux", "mark") and nx.head.head == t)):
            add(f"{'nto' if nx.dep_ == 'aux' else 'n'}|{lem(t)} {nx.lower_}", t, nx)
        # 介系詞片語：in terms of、at ease、as a result、on the other hand
        if t.pos_ in ("ADP", "SCONJ"):
            for o in t.children:
                if o.dep_ in ("pobj", "pcomp", "amod", "advmod") and 0 < o.i - t.i <= 4:
                    if any(doc[k].pos_ in ("PROPN", "NUM", "PUNCT") for k in range(t.i, o.i + 1)): continue
                    txt = " ".join(x.lower_ for x in doc[t.i:o.i + 1]); add(f"p|{txt}", t, o)
                    if o.i + 1 < n and doc[o.i + 1].pos_ in ("ADP", "SCONJ") and doc[o.i + 1].head == o: add(f"p3|{txt} {doc[o.i+1].lower_}", t, doc[o.i + 1])
    return [[k, a, b] for (k, a, b) in res]
GL = {"met": "meet", "scheduled": "schedule", "used": "use", "served": "serve", "translated": "translate", "transformed": "transform"}   # 造句指定的過去分詞也接受原形變化
AMB = set("on in over around through along by about across behind".split())
PART = set("behind".split()) | set("up down out off on in over away back around through along apart ahead aside forward by about across together".split())

if __name__ == "__main__":
    if "shard" in ARG:
        import spacy
        i, n = map(int, ARG["shard"].split("/")); nlp = spacy.load("en_core_web_sm", disable=["ner"])
        rows = corpus()[i::n]; out = []
        for doc, src in nlp.pipe(rows, as_tuples=True, batch_size=256):
            starts = {m.start(): k for k, m in enumerate(WORD.finditer(doc.text))}
            out.append({"s": doc.text, "src": src, "c": cands(doc, starts)})
        (V2 / f"cand-{i}.json").write_text(json.dumps(out, ensure_ascii=False)); print(i, len(out))
    elif "gen" in ARG:   # Mac 內建模型造的句子（v2/gen/g*.jsonl），p 是指定要用到的片語
        import spacy
        nlp = spacy.load("en_core_web_sm", disable=["ner"]); seen, rows, per = set(), [], Counter()
        ban = {x["s"] for p in V2.glob("exam*-gold.json") for x in json.load(open(p))} | {x["s"] for x in json.load(open(V2 / "dev-gold.json"))}
        for f in sorted((V2 / "gen").glob("g?.jsonl")):
            for l in open(f):
                d = json.loads(l); t = d["s"].strip()
                if t in seen or t in ban or not 6 <= len(t.split()) <= 30 or not t.isascii() or t[-1] not in ".!?": continue
                seen.add(t); rows.append((t, d)); per[d["p"]] += 1
        out = []
        for doc, d in nlp.pipe(rows, as_tuples=True, batch_size=256):
            p = d["p"]; starts = {m.start(): k for k, m in enumerate(WORD.finditer(doc.text))}
            ws = [w.lower() for w in WORD.findall(doc.text)]; lm = {k: t.lemma_.lower() for t in doc if (k := starts.get(t.idx)) is not None}
            g = [w for w in p.lower().split() if w not in ("one's",)]; hit = None   # 目標片語：每個字原形或字面相同，one's 可以是任何所有格
            full = p.lower().split(); first = full[0]; offs = 1 if first == "be" else 0; full = full[offs:]
            for i in range(len(ws) - len(full) + 1):
                if all(ws[i + q] == t or lm.get(i + q) == t or (t == "one's" and ws[i + q] in ("my", "your", "his", "her", "its", "our", "their")) or lm.get(i + q) == GL.get(t, t) for q, t in enumerate(full)): hit = [i, i + len(full)]; break
            if hit: out.append({"s": doc.text, "src": "gen", "c": cands(doc, starts), "t": hit, "p": p, **({"neg": d["neg"]} if "neg" in d else {})})
        (V2 / "cand-gen.json").write_text(json.dumps(out, ensure_ascii=False)); print("造句", len(rows), "找得到目標片語", len(out), "片語種類", len({o["p"] for o in out}))
    else:
        cnt, ex = Counter(), {}
        for i in range(int(ARG["merge"])):
            for r in json.load(open(V2 / f"cand-{i}.json")):
                for k, a, b in r["c"]:
                    cnt[k] += 1
                    if k not in ex: ex[k] = " ".join(WORD.findall(r["s"])[max(0, a - 3):b + 3])
        (V2 / "types.json").write_text(json.dumps({k: [c, ex[k]] for k, c in cnt.most_common()}, ensure_ascii=False, indent=0))
        kinds = defaultdict(lambda: [0, 0, 0, 0])
        for k, c in cnt.items():
            z = kinds[k.split("|")[0]]; z[0] += 1; z[1] += c; z[2] += c >= 3; z[3] += c >= 6
        for k, z in kinds.items(): print(k, "類型", z[0], "次數", z[1], "≥3", z[2], "≥6", z[3])
