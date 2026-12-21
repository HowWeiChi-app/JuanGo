#!/usr/bin/env python3
"""用 Gemini 標分級測試題的片語答案（第二位老師，和 Haiku 的結果比對）。
  dist/phrase-model/venv-nn/bin/python tools/phrase-model/label_gemini.py [limit=N] [model=gemini-3.5-flash-lite]
key 放在 dist/phrase-model/gemini-key.txt（權限 600，不進 git，不要印出來）。
輸出 dist/phrase-model/gemini-labels.json：{句子id: [片語, ...]}，可續跑。"""
import json, os, re, sys, time, urllib.request, urllib.error
from pathlib import Path
DIR = Path(__file__).resolve().parents[2] / "dist/phrase-model"
ARG = {a.split("=")[0]: a.split("=")[1] for a in sys.argv[1:] if "=" in a}
MODEL = ARG.get("model", "gemini-3.5-flash-lite"); LIMIT = int(ARG.get("limit", 100000)); PER = 10
KEYF = DIR / "gemini-key.txt"; OUT = DIR / "gemini-labels.json"
RULES = """You label English fixed phrases in sentences for an English learning app.
A phrase is a fixed multi-word unit a learner should memorize: phrasal verbs (rely on, refer to), verb+preposition/particle collocations (agreed to, insisted on), adjective+preposition (similar to, aware of), fixed connectors or sentence frames (such as, as a result, for example, instead of), and fixed expressions (in terms of, once again).
Do NOT label: single words; free verb+object combinations (hire engineers, saved several lives); passive 'verb-ed by' (criticized by); noun+of where 'of' just means 'of' (importance of); plain time/place adverbials (in the future, around the world, at the same time is OK as a connector); anything ending in a determiner or pronoun (changing my).
Copy each phrase EXACTLY as a contiguous substring of the sentence (same words, same order, same case). Include the whole fixed unit, not a part. Return at most 3 per sentence; return an empty list if none.
Return JSON only: {"answers":[{"n":<sentence number>,"phrases":["..."]}, ...]}"""
def load_key():
    if not KEYF.exists(): sys.exit("找不到 gemini-key.txt：請先用 Finder 或 pbpaste 放進 dist/phrase-model/，再重跑")
    k = KEYF.read_text().strip()
    if len(k) < 20: sys.exit("key 檔內容太短，請重新放")
    return k
def call(key, sentences):
    text = "\n".join(f"{i+1}. {s}" for i, s in enumerate(sentences))
    body = {"systemInstruction": {"parts": [{"text": RULES}]},
            "contents": [{"role": "user", "parts": [{"text": text}]}],
            "generationConfig": {"responseMimeType": "application/json", "temperature": 0}}
    req = urllib.request.Request(f"https://generativelanguage.googleapis.com/v1beta/models/{MODEL}:generateContent",
                                 data=json.dumps(body).encode(), headers={"Content-Type": "application/json", "x-goog-api-key": key})
    for attempt in range(4):
        try:
            with urllib.request.urlopen(req, timeout=300) as r: data = json.load(r)
            raw = data["candidates"][0]["content"]["parts"][0]["text"]
            return {a["n"]: a.get("phrases", []) for a in json.loads(raw)["answers"]}
        except urllib.error.HTTPError as e:
            if e.code in (401, 403): sys.exit(f"Gemini 拒絕 key（{e.code}）：key 可能無效或沒開權限")
            if e.code == 404: sys.exit(f"找不到模型 {MODEL}：請換 model=（可用的模型用 list_models 查）")
            time.sleep(5 * (attempt + 1))
        except Exception as ex:
            time.sleep(5 * (attempt + 1)); last = ex
    print("放棄這一批：", last if 'last' in dir() else "未知錯誤"); return {}
if __name__ == "__main__":
    test = json.load(open(DIR / "level-test.json"))[:LIMIT]
    done = json.loads(OUT.read_text()) if OUT.exists() else {}
    todo = [x for x in test if x["id"] not in done]
    if "dry" in ARG:
        print(f"待標 {len(todo)} 句（已完成 {len(done)}），模型 {MODEL}，每批 {PER} 句，約 {len(todo)//PER + 1} 次呼叫"); sys.exit()
    key = load_key()
    for i in range(0, len(todo), PER):
        chunk = todo[i:i+PER]; ans = call(key, [x["text"] for x in chunk])
        for n, x in enumerate(chunk, 1):
            ph = [p for p in ans.get(n, []) if p and p in x["text"]]   # 必須原文出現，否則丟掉
            done[x["id"]] = ph
        OUT.write_text(json.dumps(done, ensure_ascii=False, indent=1))
        print(f"{i+len(chunk)}/{len(todo)}", flush=True)
    print("完成", len(done), "句；有片語", sum(1 for v in done.values() if v), "句")
