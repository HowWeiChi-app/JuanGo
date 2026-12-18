"""分辨差異來源：用 Python 跑「同一個 CoreML int8 模型」，解碼規則和 train_bert.py 相同，再跟 Swift 的結果比。
一樣 → Swift 分詞／解碼沒錯，差異只來自 int8 壓縮；不一樣 → Swift 有 bug。
  venv-nn/bin/python swift/check_quant.py <swift-ref.json> > python 端結果；Swift 端用 main.swift 的 DUMP=1"""
import json, re, sys, numpy as np, coremltools as ct
from pathlib import Path
from transformers import AutoTokenizer
D = Path(__file__).resolve().parents[3] / "dist/phrase-model"
WORD = re.compile(r"(?:[^\W\d_]|['’])+|[,;:.!?]")
tok = AutoTokenizer.from_pretrained(D / "bert-all-MiniLM-L6-v2"); ml = ct.models.MLModel(str(D / "PhraseTagger.mlpackage")); L = 96
ref = json.load(open(sys.argv[1])); thr = ref["thr"]; out = {}
for it in ref["items"]:
    ws = WORD.findall(it["s"]); e = tok([ws], is_split_into_words=True, truncation=True, max_length=L, padding="max_length", return_tensors="np")
    lg = ml.predict({"ids": e["input_ids"].astype(np.int32), "mask": e["attention_mask"].astype(np.int32)})["logits"][0]
    p = np.exp(lg - lg.max(-1, keepdims=True)); p /= p.sum(-1, keepdims=True)
    wp = np.zeros((len(ws), 3)); wp[:, 0] = 1; prev = None
    for j, wid in enumerate(e.word_ids(0)):
        if wid is not None and wid != prev: wp[wid] = p[j]
        prev = wid
    sp, k = [], 0
    while k < len(ws):
        if wp[k, 1] > max(wp[k, 0], wp[k, 2]) * 0.5 and wp[k, 1] > 0.1:
            x = k + 1
            while x < len(ws) and wp[x, 2] > wp[x, 0]: x += 1
            if x - k >= 2 and np.mean([wp[k, 1]] + [wp[y, 2] for y in range(k + 1, x)]) >= thr: sp.append(f"{k}-{x}")
            k = x
        else: k += 1
    out[it["s"]] = sp
print(json.dumps(out, ensure_ascii=False))
