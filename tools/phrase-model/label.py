#!/usr/bin/env python3
"""標記頁：python3 tools/phrase-model/label.py，瀏覽器會自己打開。
Y＝是片語、N＝不是、S＝跳過、Z＝上一題。每按一下就存到 dist/phrase-model/labels.json，可以隨時關掉再繼續。
加 --phone：同一個 Wi-Fi 的手機也能標，用印出來的網址（帶隨機碼，沒有碼打不開）。"""
import http.server, json, os, random, secrets, subprocess, sys, threading, webbrowser
from urllib.parse import parse_qs, urlsplit
from pathlib import Path

DIR = Path(__file__).resolve().parents[2] / "dist/phrase-model"
LABELS = DIR / "labels.json"
cands = json.loads((DIR / "candidates.json").read_text())
# 抓得到和抓不到的交錯出題，同一個片語也打散：先標 300 題就兩種都有
rng = random.Random(7)
def spread(cs):
    by = {}
    for c in cs: by.setdefault(c["phrase"], []).append(c)
    for v in by.values(): rng.shuffle(v)
    out = []
    while by:
        for k in sorted(by, key=lambda _: rng.random()):
            out.append(by[k].pop())
            if not by[k]: del by[k]
    return out
a, b = spread([c for c in cands if c["rule"]]), spread([c for c in cands if not c["rule"]])
order = []
while a or b:
    if a: order.append(a.pop(0))
    if b: order.append(b.pop(0))
# 前 150 題是測試題，只有這些要人標；其餘給 Haiku 標來訓練。第一次跑就固定下來
TEST = DIR / "test_ids.json"
if not TEST.exists(): TEST.write_text(json.dumps([c["id"] for c in order[:150]]))
test_ids = set(json.loads(TEST.read_text()))
if "--round2" in sys.argv:   # 語意實驗的 50 題新考題，由 experiment.py freeze 抽好
    test_ids = set(json.loads((DIR / "test2_ids.json").read_text()))
order = [c for c in order if c["id"] in test_ids]

PAGE = r'''<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>片語標記</title>
<style>
body{font:20px/1.7 -apple-system;max-width:720px;margin:8vh auto;padding:0 20px;color:#222;background:#faf8f3}
#s{font-size:26px;margin:28px 0 10px} mark{background:#ffe27a;border-radius:4px;padding:0 2px}
#zh,#n,.hint{color:#777;font-size:16px} b.p{font-size:30px}
button{font:inherit;padding:10px 26px;margin:24px 8px 0 0;border:2px solid #222;border-radius:999px;background:#fff;cursor:pointer}
@media (max-width:600px){body{margin:3vh auto 40vh}#s{font-size:22px;margin:18px 0 8px}b.p{font-size:26px}
.hint{display:none}.bar{position:fixed;left:0;right:0;bottom:0;display:grid;grid-template-columns:1fr 1fr;gap:10px;padding:12px 14px calc(12px + env(safe-area-inset-bottom));background:#faf8f3}
.bar button{margin:0;padding:18px 0}}
button{touch-action:manipulation}
</style>
<div id="n"></div><b class="p" id="p"></b> <span id="m"></span>
<div id="s"></div><div id="zh"></div>
<div class="bar"><button data-k="y">是</button><button data-k="n">不是</button><button data-k="s">跳過</button><button data-k="z">上一題</button></div>
<p class="hint">問題只有一個：標黃的這幾個字，在這句裡是不是在用上面這個片語？拿不準就按 S。</p>
<script>
let Q=[],L={},i=0;
const $=x=>document.getElementById(x);
function marked(c){const out=document.createDocumentFragment(),re=/(?:\p{L}|['’])+/gu;let m,k=0,last=0,a=-1,b=-1;
  while((m=re.exec(c.sentence))){if(k==c.start)a=m.index;if(k==c.end-1)b=re.lastIndex;k++}
  out.append(c.sentence.slice(0,a));const e=document.createElement('mark');e.textContent=c.sentence.slice(a,b);out.append(e,c.sentence.slice(b));return out}
function show(){const done=Object.values(L).filter(v=>v!='s').length;
  if(i>=Q.length){$('s').textContent='全部標完了';return}
  const c=Q[i];$('n').textContent=`第 ${i+1} / ${Q.length} 題　已標 ${done}`+(L[c.id]?`　（這題之前按了 ${L[c.id].toUpperCase()}）`:'');
  $('p').textContent=c.phrase;$('m').textContent=c.meaning;$('s').replaceChildren(marked(c));$('zh').textContent=c.zh}
async function key(k){if(k=='z'){i=Math.max(0,i-1);return show()}
  if(!'yns'.includes(k)||k.length!=1||i>=Q.length)return;
  const id=Q[i].id;const r=await fetch('/label'+location.search,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({id,v:k})});
  if(!r.ok){alert('沒存到，終端機還開著嗎？');return}
  L[id]=k;i++;show()}
let busy=false;async function press(k){if(busy)return;busy=true;try{await key(k)}finally{busy=false}}
addEventListener('keydown',e=>{if(!e.repeat&&!e.metaKey&&!e.ctrlKey)press(e.key.toLowerCase())});
document.querySelectorAll('button').forEach(x=>x.onclick=()=>{x.blur();press(x.dataset.k)});
fetch('/data'+location.search).then(r=>r.json()).then(d=>{Q=d.q;L=d.l;i=Q.findIndex(c=>!L[c.id]);if(i<0)i=Q.length;show()});
</script>'''

TOKEN = (os.environ.get("LABEL_TOKEN") or secrets.token_urlsafe(6)) if "--phone" in sys.argv else None
labels = json.loads(LABELS.read_text()) if LABELS.exists() else {}
ids = {c["id"] for c in cands}
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def send(self, body, ctype):
        self.send_response(200); self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
    def local(self):
        if TOKEN: return secrets.compare_digest(parse_qs(urlsplit(self.path).query).get("t", [""])[0], TOKEN)
        return self.headers.get("Host", "").split(":")[0] in ("localhost", "127.0.0.1")
    def do_GET(self):
        if not self.local(): return self.send_error(403)
        route = urlsplit(self.path).path
        if route == "/data": self.send(json.dumps({"q": order, "l": labels}).encode(), "application/json")
        elif route == "/": self.send(PAGE.encode(), "text/html; charset=utf-8")
        else: self.send_error(404)
    def do_POST(self):
        route = urlsplit(self.path).path
        if not self.local() or route != "/label" or self.headers.get("Content-Type") != "application/json":
            return self.send_error(403)
        d = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if d.get("id") not in ids or d.get("v") not in ("y", "n", "s"): return self.send_error(400)
        labels[d["id"]] = d["v"]
        tmp = LABELS.with_suffix(".tmp"); tmp.write_text(json.dumps(labels, indent=0)); os.replace(tmp, LABELS)
        self.send(b"{}", "application/json")

if TOKEN:
    ip = next((x for x in (subprocess.run(["ipconfig", "getifaddr", i], capture_output=True, text=True).stdout.strip() for i in ("en0", "en1")) if x), None)
    if not ip: sys.exit("這台 Mac 沒有 Wi-Fi 位址，先連上 Wi-Fi")
    srv = http.server.HTTPServer((ip, 8791), H)
    url = f"http://{ip}:8791/?t={TOKEN}"
else:
    srv = http.server.HTTPServer(("127.0.0.1", 8791), H)
    url = "http://localhost:8791/"
print(f"標記頁：{url}   （Control+C 結束，進度已經存好）", flush=True)
if not TOKEN and "--no-open" not in sys.argv: threading.Timer(0.5, lambda: webbrowser.open(url)).start()
try: srv.serve_forever()
except KeyboardInterrupt: pass
