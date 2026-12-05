"""字庫戰爭出題器與題目品質檢查。用法：python3 questions.py [--sample N]"""
import json, random, re, sys
from collections import defaultdict
from pathlib import Path

W = [w for w in json.loads((Path(__file__).parent / "../../ios/JuanGo/words.json").read_text()) if w["lv"] in "123456"]
BY = defaultdict(list)
for w in W:
    BY[w["pos"].split("/")[0], w["lv"]].append(w)


def senses(w):
    return {p for z in w["zh"] for p in re.split(r"[，、；,;（）() ]+", z) if p}


def overlap(a, b):
    """中文意思有共用字詞就不能當干擾選項"""
    return any(x in y or y in x for x in senses(a) for y in senses(b))


def distractors(w, rng):
    out = []
    pool = BY[w["pos"].split("/")[0], w["lv"]]
    for o in rng.sample(pool, len(pool)):
        if o["w"] != w["w"] and not any(overlap(o, x) for x in [w] + out):
            out.append(o)
        if len(out) == 3:
            return out


MIN_WORDS = 8


def cloze(w):
    """例句中只出現一次原形才挖空"""
    pat = rf"(?<![\w'-]){re.escape(w['w'])}(?![\w'-])"
    ex = w.get("ex") or ""
    # 短句線索不足，常有第二個答案
    if len(ex.split()) < MIN_WORDS or len(re.findall(pat, ex, re.I)) != 1:
        return None
    # a／an 會洩漏答案開頭是不是母音
    return re.sub(r"\b[Aa]n? ____", lambda m: m[0][0] + "(n) ____", re.sub(pat, "____", ex, flags=re.I))


def stats():
    n = len(W)
    ipa = defaultdict(set)
    zh = defaultdict(set)
    for w in W:
        ipa[w.get("ipa")].add(w["w"].lower())
        zh[w["pos"], tuple(w["zh"])].add(w["w"])
    print(f"1～6 級 {n} 筆")
    print(f"可挖空 {sum(bool(cloze(w)) for w in W) / n:.1%}")
    print(f"湊得到 3 個干擾 {sum(bool(distractors(w, random.Random(0))) for w in W) / n:.1%}")
    print(f"有同音字 {sum(len(ipa[w.get('ipa')]) > 1 for w in W)}、無音標 {sum(not w.get('ipa') for w in W)}")
    print(f"中文＋詞性與別字相同（拼字題有歧義） {sum(len(zh[w['pos'], tuple(w['zh'])]) > 1 for w in W)}")


def sample(n, seed=1):
    rng = random.Random(seed)
    for i, w in enumerate(rng.sample([w for w in W if cloze(w) and distractors(w, random.Random(0))], n)):
        opts = [o["w"] for o in distractors(w, rng)]
        print(f"{i} {cloze(w)} ={w['w']} x:{','.join(opts)}")


if __name__ == "__main__":
    sample(int(sys.argv[2])) if "--sample" in sys.argv else stats()
