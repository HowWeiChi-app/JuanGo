#!/usr/bin/env python3
"""請 Claude Haiku（Message Batches，半價）直接在例句裡圈出「該當一個單位學的片語」，當訓練的正例。

  dist/phrase-model/venv/bin/python tools/phrase-model/haiku_discover.py --dry     # 只算題數與預估費用，不送
  dist/phrase-model/venv/bin/python tools/phrase-model/haiku_discover.py           # 送出並等結果
憑證：dist/phrase-model/api-key.txt（dist/ 不進 git），或 `ant auth login`。送出後 batch id 存在 haiku_discover_batch.json，
中斷了重跑會接著等同一批。結果：dist/phrase-model/haiku_discover.json {句子: [片語, ...]}。
考卷句子不送，也不會用來訓練。
"""
import json, random, sys, time
from pathlib import Path
DIR = Path(__file__).resolve().parents[2] / "dist/phrase-model"
ROOT = DIR.parents[1]
V4 = "v4" in sys.argv   # v4：同 v3 提示詞，但句子改用真實新聞（corpus.txt）
V3 = "v3" in sys.argv or V4
V2 = "v2" in sys.argv or V3   # v2：更嚴格的提示詞（擋掉第一版圈太鬆的）
OUT, STATE, KEY = DIR / ("haiku_discover4.json" if V4 else "haiku_discover3.json" if V3 else "haiku_discover2.json" if V2 else "haiku_discover.json"), DIR / ("haiku_discover4_batch.json" if V4 else "haiku_discover3_batch.json" if V3 else "haiku_discover2_batch.json" if V2 else "haiku_discover_batch.json"), DIR / "api-key.txt"
MODEL, PER_REQUEST, N_SENT = "claude-haiku-5-5", 20, int(next((a.split("=")[1] for a in sys.argv if a.startswith("n=")), 6000))

SYSTEM = """You mark phrases in English sentences for a vocabulary app used by Taiwanese students.
For each numbered sentence, list every phrase a learner should memorize as ONE unit, copied exactly as it appears (same spelling, contiguous words, same order).
Include: phrasal verbs (come across, sign up for), verb+preposition (focus on, depend on), adjective/noun+preposition (similar to, ability to, be aware of), fixed expressions and sentence patterns (instead of, a great deal of, find it hard to, tend to, in terms of), linking phrases (for example, as a result, what's more).
Mark only the fixed part: no adverb inserted inside, no extra words around it. If a verb phrase is inflected, copy the inflected form as written (came across, depending on).
Do NOT include: single words; free verb+object combinations (read a book, steal a base); ordinary place/time prepositional phrases (in the room, on Sunday); names; any word group that merely sits together.
Many sentences have no phrase at all; return an empty list for those. Answer for every sentence number."""
SYSTEM2 = SYSTEM + """

Be conservative. A wrong phrase is worse than a missed one.
- Return at most 2 phrases per sentence, and an empty list when unsure.
- Return the SHORTEST span that is the fixed unit: "refused to" (not "refused to eat"), "depend on" written as it appears ("depends on"), "similar to".
- Never include subordinators or conjunctions alone (although, despite, because, so that, before, after).
- A phrase must be one of: (1) phrasal verb / verb+particle, (2) verb or adjective or noun that takes a specific preposition (rely on, afraid of, reason for), (3) a fixed expression or sentence frame (in terms of, a great deal of, when it comes to).
- Wrong examples you must NOT return: "hire engineers", "saved several lives", "got a boil on", "prepared outside", "largely lost", "refused to eat", "kept any potential conflict confined to", "raised new capital", "act with impunity", "Many of".""" 
SYSTEM3 = SYSTEM + """

Rules for this batch (be precise, not shy):
- Return up to 3 phrases per sentence; return [] only when there really is none.
- Return the SHORTEST contiguous span that is the fixed unit, with no slot words: "rely on" as written ("relied on"), "refused to", "similar to", "find it hard to", "pose a danger to", "take part in", "a great deal of", "as a result", "for example".
- Linking phrases and sentence frames count (for example, more specifically, what's more, by doing that, in terms of, when it comes to).
- Do NOT return: single words (despite, although); subordinators alone; passives with by (criticized by); free verb+object (hire engineers, saved several lives); plain place/time phrases (in the future, around the world, in the room); noun+of where "of" just means "的" (importance of, spread of).""" 
SCHEMA = {"type": "object", "additionalProperties": False, "required": ["answers"], "properties": {"answers": {"type": "array", "items": {
    "type": "object", "additionalProperties": False, "required": ["n", "phrases"],
    "properties": {"n": {"type": "integer"}, "phrases": {"type": "array", "items": {"type": "string"}}}}}}}

def sentences():
    if V4: return open(DIR / "corpus.txt").read().split("\n")[:N_SENT]
    random.seed(3)
    ws = json.load(open(ROOT / "ios/JuanGo/words.json"))
    s = list(dict.fromkeys(w[k] for w in ws for k in ("ex", "ex2") if w.get(k)))
    random.shuffle(s)
    return s[6000:6000 + N_SENT] if V3 else s[:N_SENT]   # v3：用 v1/v2 沒標過的句子

def params(chunk):
    text = "\n".join(f"{n}. {s}" for n, s in enumerate(chunk, 1))
    return {"model": MODEL, "max_tokens": 4000, "system": SYSTEM3 if V3 else SYSTEM2 if V2 else SYSTEM,
            "output_config": {"effort": "low", "format": {"type": "json_schema", "schema": SCHEMA}},
            "messages": [{"role": "user", "content": text}]}

sents = sentences()
done = json.loads(OUT.read_text()) if OUT.exists() else {}
todo = [s for s in sents if s not in done]
chunks = [todo[i:i + PER_REQUEST] for i in range(0, len(todo), PER_REQUEST)]
if "--dry" in sys.argv:
    tin = sum((len(SYSTEM) + sum(len(s) + 5 for s in c)) / 4 for c in chunks)   # 約 4 字元 1 token
    tout = len(todo) * 18
    print(f"{len(todo)} 句、{len(chunks)} 個 request、{MODEL}（batch 半價）")
    print(f"預估：約 {tin/1e6:.2f}M 輸入 token、{tout/1e6:.2f}M 輸出 token，費用約 US${(tin*0.05 + tout*0.25)/1e6:.2f}（粗估，實際以送出後印的為準）")
    print(json.dumps(params(chunks[0])["messages"][0]["content"][:300], ensure_ascii=False)); sys.exit()

import anthropic
client = anthropic.Anthropic(api_key=KEY.read_text().strip()) if KEY.exists() else anthropic.Anthropic()
if STATE.exists():
    state = json.loads(STATE.read_text())
else:
    if not todo: sys.exit(f"都標完了：{len(done)} 句")
    reqs = [{"custom_id": f"c{i}", "params": params(ch)} for i, ch in enumerate(chunks)]
    batch = client.messages.batches.create(requests=reqs)
    state = {"id": batch.id, "chunks": {f"c{i}": ch for i, ch in enumerate(chunks)}}
    STATE.write_text(json.dumps(state)); print(f"已送出 {len(todo)} 句，batch {batch.id}", flush=True)
while (b := client.messages.batches.retrieve(state["id"])).processing_status != "ended":
    print(f"等待中，還有 {b.request_counts.processing} 個 request", flush=True); time.sleep(30)
tin = tout = bad = 0
for r in client.messages.batches.results(state["id"]):
    ch = state["chunks"][r.custom_id]
    if r.result.type != "succeeded": bad += 1; print(r.custom_id, r.result.type); continue
    m = r.result.message; tin += m.usage.input_tokens; tout += m.usage.output_tokens
    try: answers = json.loads(next(x.text for x in m.content if x.type == "text"))["answers"]
    except Exception: bad += 1; print(r.custom_id, "回覆不完整", m.stop_reason); continue
    for a in answers:
        if 1 <= a["n"] <= len(ch): done[ch[a["n"] - 1]] = a["phrases"]
OUT.write_text(json.dumps(done, ensure_ascii=False)); STATE.unlink()
print(f"完成：{len(done)} 句有答案（{bad} 個 request 失敗）；花費約 US${(tin*0.05 + tout*0.25)/1e6:.3f}（{tin} in / {tout} out）")
