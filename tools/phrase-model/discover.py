#!/usr/bin/env python3
"""不看片語清單，從句子裡找「可能是片語」的位置（候選），並用考卷測試集量召回率。

  python3 tools/phrase-model/discover.py            # 量 dist/phrase-model/exam-set-*.json
  python3 tools/phrase-model/discover.py "He gave it a try."   # 看一句的候選

三種來源：
  verb   動詞（可帶最多 2 個字）＋介系詞／副詞，再接一個介系詞：came up with、find it hard to
  prep   (be)＋形容詞／名詞＋介系詞：similar to、ability to、be aware of
  ngram  內建例句裡反覆出現的 2～4 字組合（固定說法：instead of、a great deal of、at ease）
還沒有「是不是片語」的判斷，這份只量「該找的有沒有被找到」。
"""
import json, re, sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SETS = ROOT / "dist/phrase-model"

PARTICLES = set("up down out off on in over away back around across through along into onto apart ahead aside forward".split())
PREPS = set("to for from with of at by about against toward towards after before between among as like than under upon without within".split()) | PARTICLES
BE = set("be am is are was were been being".split())
IRREG = {"came": "come", "found": "find", "kept": "keep", "took": "take", "gave": "give", "went": "go", "made": "make",
         "said": "say", "sent": "send", "spoke": "speak", "ran": "run", "got": "get", "put": "put", "set": "set",
         "brought": "bring", "held": "hold", "stood": "stand", "led": "lead", "thought": "think", "told": "tell",
         "saw": "see", "knew": "know", "wrote": "write", "began": "begin", "left": "leave", "felt": "feel",
         "met": "meet", "paid": "pay", "sat": "sit", "lay": "lie", "fell": "fall", "drew": "draw", "grew": "grow"}
NOT_START = set("the and or but so if that which who".split())
NOT_END = set("the a an and or but so if that which who his her their its my your our".split())


def tokens(s):
    return re.findall(r"(?:[^\W\d_]|')+|[,;:.!?]", s.lower().replace("’", "'"))


def lemmas(w):
    c = {w}
    if w in IRREG:
        c.add(IRREG[w])
    if w.endswith("ies"): c.add(w[:-3] + "y")
    if w.endswith("es"): c.add(w[:-2])
    if w.endswith("s"): c.add(w[:-1])
    if w.endswith("ied"): c.add(w[:-3] + "y")
    if w.endswith("ing"): c |= {w[:-3], w[:-3] + "e", w[:-4]}
    if w.endswith("ed"): c |= {w[:-2], w[:-1], w[:-3]}
    return c


def load_lexicon():
    ws = json.load(open(ROOT / "ios/JuanGo/words.json"))
    pos = {}
    for w in ws:
        if " " in w["w"]: continue
        pos.setdefault(w["w"].lower(), set()).update(p.strip(". ") for p in re.split(r"[,/;& ]+", w.get("pos", "")) if p.strip(". "))
    sents = []
    for w in ws:
        for k in ("ex", "ex2"):
            if w.get(k): sents.append(tokens(w[k]))
    return pos, sents


def build_ngrams(sents, minc=3):
    c = Counter()
    for s in sents:
        for n in (2, 3, 4):
            for i in range(len(s) - n + 1):
                g = tuple(s[i:i + n])
                if any(t in ",;:.!?" for t in g) or g[0] in NOT_START or g[-1] in NOT_END: continue
                c[g] += 1
    # 要有至少一個虛詞（介系詞、冠詞、連接詞），否則只是常見的名詞組合
    fw = PREPS | set("a an the and or not no all so as it that this".split())
    return {g for g, n in c.items() if n >= minc and any(t in fw for t in g)}


class Finder:
    def __init__(self):
        self.pos, sents = load_lexicon()
        self.ngrams = build_ngrams(sents)

    def has(self, w, *kinds):
        return any(k in self.pos.get(l, ()) for l in lemmas(w) for k in kinds)

    def verb(self, w): return w not in PREPS and w not in BE and self.has(w, "v", "vt", "vi")
    def adjnoun(self, w): return w not in PREPS and self.has(w, "adj", "a", "n")

    def find(self, text):
        t = tokens(text)
        out = {}
        def add(i, j, src):
            if j - i >= 2 and not any(x in ",;:.!?" for x in t[i:j]):
                out.setdefault((i, j), set()).add(src)
        for i, w in enumerate(t):
            if self.verb(w):
                for gap in range(0, 3):
                    k = i + 1 + gap
                    if k >= len(t) or any(x in ",;:.!?" for x in t[i + 1:k]): break
                    if gap and (t[i + 1] in PREPS): break
                    if t[k] in PREPS:
                        add(i, k + 1, "verb")
                        if k + 1 < len(t) and t[k] in PARTICLES and t[k + 1] in PREPS:
                            add(i, k + 2, "verb")
                        break
            if w in PREPS and i > 0 and (self.adjnoun(t[i - 1]) or t[i - 1] in ("hopes", "case", "terms")):
                s = i - 1
                if s > 0 and t[s - 1] in BE: s -= 1
                add(s, i + 1, "prep")
        for n in (2, 3, 4):
            for i in range(len(t) - n + 1):
                if tuple(t[i:i + n]) in self.ngrams: add(i, i + n, "ngram")
        # lead：句首到第一個逗號之間（More specifically, / What's more, / By doing that,）
        for k, x in enumerate(t):
            if x == "," and 2 <= k <= 5 and "," not in t[:k]: add(0, k, "lead")
            if x == "," and k + 1 < len(t):
                for m in range(k + 1, min(k + 6, len(t))):
                    if t[m] == ",": add(k + 1, m, "lead") if 2 <= m - k - 1 <= 4 else None; break
        # vwin：動詞後面接 1～3 個字（give it a try、mean no harm、went viral、spends hours）
        for i, w in enumerate(t):
            if self.verb(w):
                for n in (2, 3, 4):
                    j = i + n
                    if j <= len(t) and not any(x in ",;:.!?" for x in t[i:j]) and t[j - 1] not in NOT_END:
                        add(i, j, "vwin")
        # as..as：as close to him or her as possible
        for i, w in enumerate(t):
            if w == "as":
                for j in range(i + 2, min(i + 9, len(t))):
                    if t[j] == "as": add(i, j + 2 if j + 1 < len(t) and t[j + 1] in ("possible", "much", "many", "well", "long") else j + 1, "asas"); break
        return t, out


def iou(a, b):
    inter = max(0, min(a[1], b[1]) - max(a[0], b[0]))
    return inter / (max(a[1], b[1]) - min(a[0], b[0]))


def gold_spans(sent):
    t = tokens(sent["text"])
    res = []
    for sp in sent["spans"]:
        g = tokens(sp["surface"])
        for i in range(len(t) - len(g) + 1):
            if t[i:i + len(g)] == g:
                res.append(((i, i + len(g)), sp)); break
    return res


def evaluate():
    f = Finder()
    for path in sorted(SETS.glob("exam-set-*.json")):
        data = json.load(open(path))
        tot = hit = ncand = nsent = 0
        by = Counter(); miss = []
        for s in data["sentences"]:
            t, cands = f.find(s["text"])
            nsent += 1; ncand += len(cands)
            for g, sp in gold_spans(s):
                tot += 1
                srcs = {src for c, ss in cands.items() if iou(g, c) >= 0.5 for src in ss}
                if srcs:
                    hit += 1
                    for x in srcs: by[x] += 1
                else:
                    miss.append(sp["surface"])
        print(f"{path.name}: 標準答案 {tot}，找到 {hit}（{hit/tot:.0%}），候選 {ncand}（每句 {ncand/nsent:.1f}）")
        print("  各來源命中:", dict(by))
        print("  漏掉:", miss)


if __name__ == "__main__":
    if len(sys.argv) > 1:
        t, c = Finder().find(" ".join(sys.argv[1:]))
        for (i, j), ss in sorted(c.items()): print(" ".join(t[i:j]), sorted(ss))
    else:
        evaluate()
