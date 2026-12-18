#!/usr/bin/env python3
"""把考卷句子的所有候選匯出給 apple_label 判斷（量它準不準）。輸出在 dist/phrase-model/apple/。"""
import json, re, sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
import discover as D

def marked(text, i, j):
    sp = [m.span() for m in re.finditer(r"(?:[^\W\d_]|['’])+|[,;:.!?]", text)]
    a, b = sp[i][0], sp[j - 1][1]
    return text[:a] + "[[" + text[a:b] + "]]" + text[b:]

if __name__ == "__main__":
    F = D.Finder(); out = []; meta = {}
    for path in sorted(D.SETS.glob("exam-set-*.json")):
        for s in json.load(open(path))["sentences"]:
            gold = [g for g, _ in D.gold_spans(s)]
            t, c = F.find(s["text"])
            if len(re.findall(r"(?:[^\W\d_]|['’])+|[,;:.!?]", s["text"])) != len(t): continue
            for (i, j), ss in c.items():
                cid = f"{path.stem}-{s['id']}-{i}-{j}"
                out.append({"id": cid, "s": marked(s["text"], i, j)})
                meta[cid] = int(any(D.iou((i, j), g) >= 0.5 for g in gold))
    (D.SETS / "apple/exam-in.jsonl").write_text("\n".join(json.dumps(x, ensure_ascii=False) for x in out))
    (D.SETS / "apple/exam-gold.json").write_text(json.dumps(meta))
    print(len(out), "個候選，其中答案", sum(meta.values()))
