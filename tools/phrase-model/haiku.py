#!/usr/bin/env python3
"""用 Claude Haiku（Message Batches API）標訓練題。

  dist/phrase-model/venv/bin/python tools/phrase-model/haiku.py

憑證：`ant auth login`、環境變數 ANTHROPIC_API_KEY，或把 key 放在 dist/phrase-model/api-key.txt（dist/ 不進 git）。
送出後 batch id 會存起來，中斷了重跑這支會接著等同一批，不會重送。結果存到 dist/phrase-model/haiku.json。
測試題也會請 Haiku 答一次（只拿來跟模型比分數，不拿來訓練），人標的答案不會送出去。
"""
import json, sys, time
from pathlib import Path
import anthropic

DIR = Path(__file__).resolve().parents[2] / "dist/phrase-model"
OUT, STATE, KEY = DIR / "haiku.json", DIR / "haiku_batch.json", DIR / "api-key.txt"
MODEL, PER_REQUEST = "claude-haiku-5-5", 20

SYSTEM = """你在標記英文片語資料。每一題給你：一個片語和它的中文意思、一句英文（目標的幾個字用 [[ ]] 括起來）、整句中譯。
判斷 [[ ]] 裡的字在這句裡是不是在使用這個片語（這個意思、這個結構）。
y：是。時態變化、中間插入受詞或副詞但仍是這個片語，都算是。
n：不是。字剛好排在一起，或屬於別的結構（例如 so gentle that 是 so...that「如此…以致於」，不是 so that「為了」）。
s：真的無法判斷。
每一題都要回答，n 欄填題號。"""

SCHEMA = {"type": "object", "additionalProperties": False, "required": ["answers"], "properties": {
    "answers": {"type": "array", "items": {"type": "object", "additionalProperties": False, "required": ["n", "v"],
        "properties": {"n": {"type": "integer"}, "v": {"type": "string", "enum": ["y", "n", "s"]}}}}}}

def marked(c):
    import re
    spans = [m.span() for m in re.finditer(r"(?:[^\W\d_]|['\u2019])+", c["sentence"])]
    a, b, s = spans[c["start"]][0], spans[c["end"] - 1][1], c["sentence"]
    return s[:a] + "[[" + s[a:b] + "]]" + s[b:]

cands = json.loads((DIR / "candidates.json").read_text())
chunks = [cands[i:i + PER_REQUEST] for i in range(0, len(cands), PER_REQUEST)]
def params(chunk):
    text = "\n\n".join(f"{n}. 片語：{c['phrase']}（{c['meaning']}）\n句子：{marked(c)}\n中譯：{c['zh']}" for n, c in enumerate(chunk, 1))
    return {"model": MODEL, "max_tokens": 8000, "system": SYSTEM,
            "output_config": {"effort": "low", "format": {"type": "json_schema", "schema": SCHEMA}},
            "messages": [{"role": "user", "content": text}]}

if "--dry" in sys.argv:
    p = params(chunks[0]); print(len(cands), "題，", len(chunks), "個 request"); print(p["messages"][0]["content"][:700]); sys.exit()

client = anthropic.Anthropic(api_key=KEY.read_text().strip()) if KEY.exists() else anthropic.Anthropic()
done = json.loads(OUT.read_text()) if OUT.exists() else {}
if STATE.exists():
    state = json.loads(STATE.read_text())
else:
    todo = [c for c in cands if c["id"] not in done]
    if not todo: sys.exit(f"都標完了：{len(done)} 題")
    chunks = [todo[i:i + PER_REQUEST] for i in range(0, len(todo), PER_REQUEST)]
    reqs = [{"custom_id": f"c{i}", "params": params(ch)} for i, ch in enumerate(chunks)]
    batch = client.messages.batches.create(requests=reqs)
    state = {"id": batch.id, "chunks": {f"c{i}": [c["id"] for c in ch] for i, ch in enumerate(chunks)}}
    STATE.write_text(json.dumps(state))
    print(f"已送出 {len(todo)} 題，batch {batch.id}", flush=True)

while (b := client.messages.batches.retrieve(state["id"])).processing_status != "ended":
    print(f"等待中，還有 {b.request_counts.processing} 個 request", flush=True); time.sleep(30)

tin = tout = bad = 0
for r in client.messages.batches.results(state["id"]):
    ids = state["chunks"][r.custom_id]
    if r.result.type != "succeeded":
        bad += 1; print(r.custom_id, r.result.type, getattr(r.result, "error", "")); continue
    m = r.result.message
    tin += m.usage.input_tokens; tout += m.usage.output_tokens
    text = next((x.text for x in m.content if x.type == "text"), "")
    try: answers = json.loads(text)["answers"]
    except (ValueError, KeyError): bad += 1; print(r.custom_id, "回覆不完整", m.stop_reason); continue
    for a in answers:
        if 1 <= a["n"] <= len(ids): done[ids[a["n"] - 1]] = a["v"]
OUT.write_text(json.dumps(done, indent=0)); STATE.unlink()
left = len(cands) - sum(c["id"] in done for c in cands)
print(f"完成：{len(done)} 題有答案，{left} 題沒有（{bad} 個 request 失敗）。")
print(f"花費約 US${(tin * 0.05 + tout * 0.25) / 1e6:.3f}（{tin} in / {tout} out，batch 半價）")
if left: print("再跑一次這支會只補沒答案的題目。")
