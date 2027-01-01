#!/usr/bin/env python3
"""考古題建檔：照 來源.json 從官方網站下載試題和答案到 tools/exams/pdf/（不進 git），並把檔案指紋寫回清單。
  python3 tools/exams/下載考古題.py            下載還沒有的，並核對全部指紋
新增一年：在 來源.json 的 papers 加一筆（paper、answers 填官方下載網址），再跑一次。
檔案和清單的指紋不同時會停下來：可能是官方換過檔，要先看過差在哪再更新。"""
import datetime, hashlib, json, os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
LIST = os.path.join(HERE, "來源.json")
data = json.load(open(LIST, encoding="utf-8"))
os.makedirs(os.path.join(HERE, "pdf"), exist_ok=True)

def fetch(job):
    p, part = job
    name = f"{p['id']}-{part}.pdf"
    path, src = os.path.join(HERE, "pdf", name), p[part]
    if not os.path.exists(path):
        subprocess.run(["curl", "-sfL", "--max-time", "90", "-A", "Mozilla/5.0", "-o", path, src["url"]])
        src["fetched"] = datetime.date.today().isoformat()
    body = open(path, "rb").read() if os.path.exists(path) else b""
    if not body.startswith(b"%PDF"):
        if body: os.remove(path)
        return f"失敗：{name}：沒有拿到 PDF"
    sha = hashlib.sha256(body).hexdigest()
    if src.get("sha256", sha) != sha: return f"失敗：{name}：和清單的指紋不同"
    src["sha256"] = sha

with ThreadPoolExecutor(4) as pool:
    bad = [r for r in pool.map(fetch, [(p, part) for p in data["papers"] for part in ("paper", "answers")]) if r]
json.dump(data, open(LIST, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("\n".join(bad) or f"{len(data['papers'])} 份考卷都在，指紋都對")
sys.exit(bool(bad))
