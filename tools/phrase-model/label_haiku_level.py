#!/usr/bin/env python3
"""用 Haiku 標分級測試題（第一位老師）。規則與 label_gemini.py 相同，方便比對。
輸出 dist/phrase-model/haiku-level-labels.json，可續跑。key 讀 dist/phrase-model/api-key.txt，不印出。"""
import json, sys
from pathlib import Path
import anthropic
sys.path.insert(0, str(Path(__file__).parent))
from label_gemini import RULES, DIR
OUT = DIR / "haiku-level-labels.json"; MODEL = "claude-haiku-5-5"; PER = 10
key = (DIR / "api-key.txt").read_text().strip()
client = anthropic.Anthropic(api_key=key)
SCHEMA = {"type": "object", "additionalProperties": False, "required": ["answers"], "properties": {"answers": {"type": "array", "items": {
    "type": "object", "additionalProperties": False, "required": ["n", "phrases"], "properties": {"n": {"type": "integer"}, "phrases": {"type": "array", "items": {"type": "string"}}}}}}}
test = json.load(open(DIR / "level-test.json"))
done = json.loads(OUT.read_text()) if OUT.exists() else {}
todo = [x for x in test if x["id"] not in done]
for i in range(0, len(todo), PER):
    chunk = todo[i:i+PER]
    text = "\n".join(f"{n}. {x['text']}" for n, x in enumerate(chunk, 1))
    r = client.messages.create(model=MODEL, max_tokens=1500, system=RULES,
        messages=[{"role": "user", "content": text}],
        output_config={"format": {"type": "json_schema", "schema": SCHEMA}})
    txt = next(b.text for b in r.content if b.type == "text")
    ans = {a["n"]: a["phrases"] for a in json.loads(txt)["answers"]}
    for n, x in enumerate(chunk, 1):
        done[x["id"]] = [p for p in ans.get(n, []) if p and p in x["text"]]
    OUT.write_text(json.dumps(done, ensure_ascii=False, indent=1))
    print(f"{i+len(chunk)}/{len(todo)}", flush=True)
print("完成", len(done))
