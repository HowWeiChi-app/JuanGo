"""把 agy（2570 句）與 Opus（2430 句）的標籤合成同一套標準：刪掉違反標註規則的類別，輸出 clean5000.json（句子 → 片語）"""
import json, glob
D = "dist/phrase-model/"
DROP = set("""
at first|no longer|in the wild|on the outskirts|on the outskirts of|at any moment|at the foot of|at home|at the end of|at the front of|in the middle of|in the center of|on the other side of|over there|long ago|all night long|late into the night|for a while|a long time|once a week|near the|far away|on top of|in front of|next to|by my side|against the wind|on tv|for dinner
smiled at|smiles at|waved at|waves at|waved to|waited for|wait for|waiting for|searching for|searched for|stare at|gazed at|look at|looks at|talk about|talked about|wrote about|paid for|pay for|paying for|hope for|hoped for|arrived at|arrives at|arrive at|moved to|moves to|returned to|came to|came from|comes from|stayed at|landed on|drove by|go past|moves through|runs along|leaned against|leaned on|hangs from|merged with|study for|shouted to|apologized to|bows to|pray to|bark at|knocking at|blow on|chewed on|gnawing on|steal from|lying to|fought for|begs for|asked me for|caring for|pulled slowly into|flows forth|starts with|starts every class with|ended with|surprised by|behind by|drift down|dropped to
interest in|belief in|damage to|reason for|argument for|advice on|answer to|conflict over|connection between|connection with|difference between|power over|congratulation on|addition to|caused damage to|did damage to|cost of living|part of|out of
take the bus|takes the train|goes to school|go to school|goes to work|goes to bed|goes hiking|goes running|goes shopping|stay home|come home|get home|walk the dog|walks his dog|has breakfast|has dinner|have lunch|have a meeting|had a picnic|take a shower|took medicine|takes a trip|took a trip|does exercise|went for a walk|turn left|had an accident|has a fever|take a rest|keep healthy|stay calm|deliver a speech|gave the order|made a copy of|made a quick decision|made an attack on|made a claim for|filed a claim|made a cute face|showed concern
a little|a few|very much|thank you|good night|excuse me|good job|ice cream|washing machine|ferris wheel|national anthem|bank account|climate change|social media|second language|fire alarm|finish line|deck of cards|how to|what time|had to|have to|able to|ready to|plans to|continue to|means to|likely to|free to|fails to|it is possible to|this is the first time|was born|millions of|thousands of|a total of|more than|a cup of|a glass of|a cake of soap|a pair of|a piece of|a bit of|right and wrong|on a basis of
""".replace("\n", "|").split("|")) - {""}
text = {x["id"]: x["text"] for x in json.load(open(D + "train-sentences-agy.json"))}
for x in json.load(open(D + "cc-batch-items.json")): text[x["id"]] = x["text"]
raw = json.load(open(D + "merged5000-raw.json"))["labels"]
out, dropped = {}, 0
for i, phs in raw.items():
    keep = [p for p in phs if p.lower() not in DROP]
    dropped += len(phs) - len(keep)
    out[text[i]] = keep
json.dump(out, open(D + "clean5000.json", "w"), ensure_ascii=False, indent=0)
print(f"{len(out)} 句；刪掉 {dropped} 個；剩 {sum(len(v) for v in out.values())} 個片語，有片語的句子 {sum(1 for v in out.values() if v)} 句")

# ---- 第二輪（cc2，模型 B 篩過的 1639 句，Opus 子代理盲標）：同一個 DROP 清理，輸出 clean-round2.json
import os
if os.path.exists(D + "cc2-labels-opus2.json"):
    t2 = {x["id"]: x["text"] for x in json.load(open(D + "cc2-batch-items.json"))}
    r2 = json.load(open(D + "cc2-labels-opus2.json")); o2, d2 = {}, 0
    for i, phs in r2.items():
        keep = [p for p in phs if p.lower() not in DROP]; d2 += len(phs) - len(keep); o2[t2[i]] = keep
    json.dump(o2, open(D + "clean-round2.json", "w"), ensure_ascii=False, indent=0)
    print(f"第二輪：{len(o2)} 句；刪掉 {d2} 個；剩 {sum(len(v) for v in o2.values())} 個片語，有片語的句子 {sum(1 for v in o2.values() if v)} 句")
