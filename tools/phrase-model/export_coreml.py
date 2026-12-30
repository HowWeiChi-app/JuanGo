#!/usr/bin/env python3
"""把微調好的小模型轉成 CoreML（int8），並用同一批句子比對 PyTorch 與 CoreML 的輸出是否一致。
  dist/phrase-model/venv-nn/bin/python tools/phrase-model/export_coreml.py
輸出 dist/phrase-model/PhraseTagger.mlpackage 與 vocab.txt（App 的 WordPiece 分詞要用）"""
import numpy as np, torch, coremltools as ct
from pathlib import Path
from transformers import AutoModelForTokenClassification, AutoTokenizer
from coremltools.optimize.coreml import OpLinearQuantizerConfig, OptimizationConfig, linear_quantize_weights

DIR = Path(__file__).resolve().parents[2] / "dist/phrase-model"
SRC = DIR / __import__("os").environ.get("SRC", "bert-all-MiniLM-L6-v2"); L = 96   # SRC=bert-clean-ft 可換模型資料夾
tok = AutoTokenizer.from_pretrained(SRC)
m = AutoModelForTokenClassification.from_pretrained(SRC, attn_implementation="eager").eval()

class W(torch.nn.Module):
    def __init__(s, m): super().__init__(); s.m = m
    def forward(s, ids, mask):   # 自己組注意力遮罩，避開 transformers 內 CoreML 不支援的 new_ones
        ext = (1.0 - mask[:, None, None, :].float()) * -10000.0
        h = s.m.bert.encoder(s.m.bert.embeddings(input_ids=ids), attention_mask=ext)
        h = h[0] if isinstance(h, tuple) else h.last_hidden_state
        return s.m.classifier(h)
ids = torch.randint(1000, 2000, (1, L)); mask = torch.ones(1, L, dtype=torch.long)
tr = torch.jit.trace(W(m), (ids, mask))
ml = ct.convert(tr, inputs=[ct.TensorType("ids", (1, L), dtype=np.int32), ct.TensorType("mask", (1, L), dtype=np.int32)],
                outputs=[ct.TensorType("logits")], minimum_deployment_target=ct.target.iOS17, convert_to="mlprogram")
FP16 = "fp16" in __import__("sys").argv   # 不壓縮的 45MB 版，拿來比準度
if not FP16: ml = linear_quantize_weights(ml, OptimizationConfig(global_config=OpLinearQuantizerConfig(mode="linear_symmetric", dtype="int8")))
out = DIR / __import__("os").environ.get("OUT", "PhraseTagger16.mlpackage" if FP16 else "PhraseTagger.mlpackage"); ml.save(str(out))   # OUT=檔名：另存，不蓋掉現用的
(DIR / "vocab.txt").write_text("\n".join(w for w, _ in sorted(tok.get_vocab().items(), key=lambda x: x[1])) + "\n"); print("saved", out)

# 一致性：同樣的句子，PyTorch 和 CoreML 的逐字答案相同的比例
S = ["The coach instructed the player to steal a base.", "She was forced to leave after the earthquake.", "Aside from that, body language also plays an important part in romantic relationships.",
     "After her parents passed away, her aunt became her legal guardian.", "They refused to rely on the old machine."]
same = tot = 0
for s in S:
    e = tok(s, padding="max_length", max_length=L, truncation=True, return_tensors="pt")
    with torch.no_grad(): a = m(**e).logits[0].argmax(-1).numpy()
    b = ml.predict({"ids": e["input_ids"].numpy().astype(np.int32), "mask": e["attention_mask"].numpy().astype(np.int32)})["logits"][0].argmax(-1)
    n = int(e["attention_mask"].sum()); same += int((a[:n] == b[:n]).sum()); tot += n
print(f"PyTorch 與 CoreML(int8) 逐字答案一致：{same}/{tot}")
