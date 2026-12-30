#!/usr/bin/env python3
"""從 words.json 的例句撈出「可能是片語」的位置，給人標記。

用法（repo 根目錄）：python3 tools/phrase-model/extract.py
輸出：dist/phrase-model/candidates.json（dist/ 不進 git）
片語清單用公開金鑰向 Supabase 讀（和 App 同一支 phrases_since），只讀。
"""
import hashlib, json, re, ssl, urllib.request
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "dist/phrase-model"
MAX_GAP = 3

def config():
    t = (ROOT / "ios/JuanGo/Cloud.swift").read_text()
    url = re.search(r'static let url = URL\(string: "([^"]+)"', t).group(1)
    key = re.search(r'static let key = "([^"]+)"', t).group(1)
    return url, key

def phrases():
    url, key = config()
    req = urllib.request.Request(url + "/rest/v1/rpc/phrases_since", method="POST",
        data=json.dumps({"p_since": "1970-01-01T00:00:00Z"}).encode(),
        headers={"apikey": key, "Authorization": "Bearer " + key, "Content-Type": "application/json"})
    ctx = ssl.create_default_context(cafile="/etc/ssl/cert.pem")
    with urllib.request.urlopen(req, timeout=30, context=ctx) as r:
        return [p for p in json.load(r) if not p.get("deleted_at")]

def tokens(s):  # 和 SenseStore.tokens 一樣：小寫，字母和 ' 以外都當分隔
    return re.findall(r"(?:[^\W\d_]|')+", s.lower().replace("’", "'"))

def patterns(p):
    """(第一個字的所有變化, 後面固定的字)。be 片語另外允許沒有 be。"""
    base = tokens(p["phrase"])
    heads, tails = {base[0]}, {tuple(base[1:])}
    for f in p.get("forms") or []:
        if f.get("kind") == "separated_pronoun":
            continue
        t = tokens(f["form_key"])
        if len(t) == len(base):
            heads.add(t[0])
    if base[0] == "be":
        heads |= {"am", "is", "are", "was", "were", "been", "being"}
    return heads, tuple(base[1:])

def find(sent, heads, tail):
    for i, w in enumerate(sent):
        if w not in heads or not tail:
            continue
        # 整串相連
        if tuple(sent[i + 1:i + 1 + len(tail)]) == tail:
            yield i, i + 1 + len(tail), 0
            continue
        # 第一個字和後面之間插了 1～MAX_GAP 個字
        for gap in range(1, MAX_GAP + 1):
            j = i + 1 + gap
            if tuple(sent[j:j + len(tail)]) == tail:
                yield i, j + len(tail), gap
                break

def main():
    ps = phrases()
    exact_forms = {" ".join(tokens(f["form_key"])) for p in ps for f in (p.get("forms") or [])}
    words = json.loads((ROOT / "ios/JuanGo/words.json").read_text())
    sents = {}
    for e in words:
        for k in ("ex", "ex2"):
            if e.get(k):
                sents.setdefault(e[k], e.get(k + "Zh") or "")
    out = []
    pats = [(p, *patterns(p)) for p in ps]
    for s, zh in sents.items():
        tk = tokens(s)
        for p, heads, tail in pats:
            for a, b, gap in find(tk, heads, tail):
                matched = " ".join(tk[a:b])
                out.append({
                    "id": hashlib.sha1(f"{p['phrase']}|{s}|{a}".encode()).hexdigest()[:16],
                    "phrase": p["phrase"], "type": p["type"], "separable": bool(p.get("separable")),
                    "meaning": "；".join(x.get("meaning_zh") or "" for x in (p.get("senses") or [])),
                    "sentence": s, "zh": zh, "tokens": tk, "start": a, "end": b, "gap": gap,
                    "rule": matched in exact_forms,   # 現在的 App 會不會說這是片語
                })
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / "candidates.json").write_text(json.dumps(out, ensure_ascii=False, indent=1))
    print(f"例句 {len(sents)}，片語 {len(ps)}，候選 {len(out)}")
    print("相連", sum(c["gap"] == 0 for c in out), "／中間有字", sum(c["gap"] > 0 for c in out),
          "／現在的 App 會抓到", sum(c["rule"] for c in out))
    for label, cs in (("App 會抓到", [c for c in out if c["rule"]]), ("App 抓不到", [c for c in out if not c["rule"]])):
        print(f"--- {label}，抽樣")
        for c in sorted(cs, key=lambda c: c["id"])[:8]:
            print(f"  [{c['phrase']}] {c['sentence']}")

if __name__ == "__main__":
    main()
