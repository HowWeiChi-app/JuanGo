#!/usr/bin/env python3
"""用 agy（Antigravity CLI）標分級測試題。模型用 agy 的清單名稱，例如 "Gemini 4 Neon (High)"。
  python3 tools/phrase-model/label_agy.py [model=...] [ids=檔案]   輸出 dist/phrase-model/agy-labels-<模型>.json，可續跑。"""
import json, re, subprocess, sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from label_gemini import RULES, DIR
ARG = {a.split("=", 1)[0]: a.split("=", 1)[1] for a in sys.argv[1:] if "=" in a}
MODEL = ARG.get("model", "Gemini 4 Neon (High)"); PER = 10
OUT = DIR / ARG.get("out", f"agy-labels-{re.sub(r'[^A-Za-z0-9]+', '_', MODEL)}.json")
def call(sents):
    text = "\n".join(f"{i+1}. {s}" for i, s in enumerate(sents))
    prompt = RULES + "\n\nSentences:\n" + text + "\nOutput the JSON only."
    r = subprocess.run(["agy", "--model", MODEL, "--output-format", "json", "--print-timeout", "240s", f"--print={prompt}"],
                       capture_output=True, text=True, timeout=400)
    out = json.loads(r.stdout.strip().splitlines()[-1])
    if out.get("status") != "SUCCESS": raise RuntimeError(out.get("error", "未知錯誤")[:200])
    body = out["response"]; body = body[body.find("{"): body.rfind("}") + 1]
    return {a["n"]: a.get("phrases", []) for a in json.loads(body)["answers"]}
if __name__ == "__main__":
    src = ARG.get("src", "level-test.json")
    t = {x["id"]: x for x in json.load(open(DIR / src))}
    ids = json.load(open(ARG["ids"])) if "ids" in ARG else list(t)
    if "shard" in ARG:   # shard=i/n 分路跑
        i_, n_ = map(int, ARG["shard"].split("/")); ids = ids[i_::n_]
    done = json.loads(OUT.read_text()) if OUT.exists() else {}
    todo = [i for i in ids if i not in done]
    for i in range(0, len(todo), PER):
        chunk = todo[i:i+PER]
        try: ans = call([t[s]["text"] for s in chunk])
        except Exception as e:
            print("失敗這一批：", str(e)[:150], flush=True)
            if any(k in str(e).lower() for k in ("quota", "usage limit")): break   # 額度用完就停，已標的都存著
            continue
        for n, s in enumerate(chunk, 1):
            done[s] = [p for p in ans.get(n, []) if p and p in t[s]["text"]]
        OUT.write_text(json.dumps(done, ensure_ascii=False, indent=1))
        print(f"{i+len(chunk)}/{len(todo)}", flush=True)
    print("完成", len(done), OUT.name)
