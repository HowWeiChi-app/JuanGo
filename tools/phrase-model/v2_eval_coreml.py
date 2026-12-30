#!/usr/bin/env python3
"""用轉好的 CoreML 檔（固定長度 96，和 App 相同）重考開發測試集與考卷。
  venv-nn/bin/python tools/phrase-model/v2_eval_coreml.py tag=v4avg-c10 pkg=HWC-Chunker-v4avg-c10.mlpackage exam=1"""
from v2_train import *
import coremltools as ct
tok = AutoTokenizer.from_pretrained(OUTM); ml = ct.models.MLModel(str(DIR / ARG["pkg"]), compute_units=ct.ComputeUnit.CPU_ONLY)
def pred(sents):
    out = []
    for s in sents:
        ws = WORD.findall(s); e = tok([ws], is_split_into_words=True, truncation=True, max_length=96, padding="max_length", return_tensors="np")
        lg = np.array(ml.predict({"ids": e["input_ids"].astype(np.int32), "mask": e["attention_mask"].astype(np.int32)})["logits"][0], dtype=np.float32)
        p = np.exp(lg - lg.max(-1, keepdims=True)); p /= p.sum(-1, keepdims=True); wp = np.zeros((len(ws), 3)); wp[:, 0] = 1; prev = None
        for j, wid in enumerate(e.word_ids(0)):
            if wid is not None and wid != prev and wid < len(ws): wp[wid] = p[j]
            prev = wid
        out.append(wp)
    return out
report(pred, "CoreML int8")
