#!/usr/bin/env python3
"""把 來源.json 裡的考卷（tools/exams/pdf/）變成 App 用的 exams.json：只收單選題，寫作、混合題和要看圖才能答的不收。
  python3 tools/exams/解析歷屆.py            全部重做，寫進兩個平台的 exams.json（要 pip install pdfplumber）
  python3 tools/exams/解析歷屆.py tve-115    只印這一份，不寫檔
不收的題目和修過的字都在 校對.json。113～115 學測已經上架，沿用 exams.json 裡的，不重做。
沒有 exam 欄位的就是學測：1.1.0 以前的 App 只認得學測。"""
import importlib.util, json, os, re, sys
from concurrent.futures import ProcessPoolExecutor
import pdfplumber

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("layout", os.path.join(HERE, "版面文字.py"))
layout = importlib.util.module_from_spec(spec); spec.loader.exec_module(layout)

SECTIONS = [("詞彙題", "vocab", "詞彙題"), ("字彙題", "vocab", "字彙題"), ("對話題", "dialog", "對話題"), ("綜合測驗", "cloze", "綜合測驗"),
            ("文意選填", "fill", "文意選填"), ("篇章結構", "structure", "篇章結構"), ("閱讀測驗", "reading", "閱讀測驗"), ("第一部分：單題", "vocab", "單題"),
            ("第二部分：題組", "reading", "題組")]
GLOSS = re.compile(r"[\ue000-\uf8ff]\s*((?:[A-Za-z][A-Za-z ]*[^\x00-\x7f\ue000-\uf8ff][^A-Za-z\ue000-\uf8ff]*)+)")   # 會考的註解框：📖 stir 攪拌
SPEAKER = re.compile(r"^[A-Z][A-Za-z.’'\- ]{0,16}\s?:\s")

def answers(path, exam):
    """題號 → 答案字母。會考一張表有五科，英語閱讀是「閱讀」那一欄"""
    out = {}
    with pdfplumber.open(path) as pdf:
        for page in pdf.pages:
            words = page.extract_words()
            if exam == "cap":
                heads = [w for w in words if w["text"] == "閱讀"]
                if not heads: continue
                mid = (heads[0]["x0"] + heads[0]["x1"]) / 2
                for w in words:
                    if w["text"].isdigit() and w["x0"] < 110:
                        hit = [a for a in words if abs(a["top"] - w["top"]) < 4 and re.fullmatch(r"[A-D]", a["text"]) and abs((a["x0"] + a["x1"]) / 2 - mid) < 16]
                        if hit: out[int(w["text"])] = hit[0]["text"]
                continue
            for w in words:
                if not re.fullmatch(r"\d{1,2}", w["text"]): continue
                right = [a for a in words if re.fullmatch(r"[A-J]+|\d+|／", a["text"]) and abs(a["top"] - w["top"]) < 6 and 0 < a["x0"] - w["x0"] < 75]
                nearest = min(right, key=lambda a: a["x0"], default=None)
                if nearest and re.fullmatch(r"[A-J]", nearest["text"]): out.setdefault(int(w["text"]), nearest["text"])
    return out

def join(parts):
    s = ""
    for t in parts:
        if s and SPEAKER.match(t): s += "\n" + t
        elif s.endswith("-") and not s.endswith(" -"): s += t
        else: s += (" " if s else "") + t
    s = re.sub(r"[ \t]+", " ", s)
    s = re.sub(r"\(\s+(?=[\u4e00-\u9fff])", "(", s); s = re.sub(r"(?<=[\u4e00-\u9fff])\s+\)", ")", s)   # ( 王冠閎 )
    s = re.sub(r"(?<=[\u4e00-\u9fff]) (?=[\u4e00-\u9fff])", "", s)
    s = re.sub(r"_{7,}", "______", s)
    s = re.sub(r"\( (?=[A-Za-z\d])", "(", s); s = re.sub(r"(?<=[A-Za-z\d]) \)", ")", s)
    s = re.sub(r"(?<=NT\$) (?=\d)|(?<=\d) (?=%)", "", s)
    return re.sub(r" (?=[,.;?!](\s|$|”))", "", s).strip()

def options(text):
    return [b.strip() for b in re.split(r"\(([A-J])\)\s*", text)[2::2]]

def furniture(l, exam):
    t = re.sub(r"\s", "", l["t"])
    return (l["p"] == 1 or l["y"] < 62 or (l["y"] > 770 and re.search(r"^-?\d*-?$|翻頁|試題結束|^-\d", t)) or "請記得" in t or "公告試題" in t
            or re.fullmatch(r"-\d+-", t) or bool(re.match(r"^(第\d+頁|共\d+頁|\d+年|英文考科)", t)) and l["y"] < 80)

def parse(p):
    exam = p["exam"]
    pdf = os.path.join(HERE, "pdf", p["id"])
    key = answers(pdf + "-answers.pdf", exam)
    groups, section, g, cur, want, note = [], None, None, None, 1, False
    def new(rng=None):
        nonlocal g, cur
        g = dict(kind=section[1], section=section[2], range=rng, lines=[], shared=[], qs=[]); cur = None; groups.append(g)
    for l in layout.lines(pdf + "-paper.pdf"):
        if furniture(l, exam): continue
        t = re.sub(r"\(\s*([A-J])\s*\)", r"(\1)", l["t"]); flat = re.sub(r"[\s‹›]", "", t)
        if re.search(r"^第貳部分|^二、非選擇題", flat): break
        hit = next((s for s in SECTIONS if s[0] in flat and re.match(r"^([一二三四五]、|[ⅠⅡⅢⅣIV]+\.|第[一二]部分：)", flat)), None)
        if hit:
            section, note = hit, True; g = cur = None
            if hit[1] in ("vocab", "dialog"): new()
            continue
        if not section: continue
        m = (re.match(r"^第(\d+)至(\d+)題為題組", flat) or re.match(r"^\((\d+)[-–－~](\d+)\)$", flat)
             or re.search(r"第(\d+)[^\d]{1,3}(\d+)題", flat) if flat[:1] in "第(▲◎" else None)
        if m: new((int(m[1]), int(m[2]))); note = flat[0] in "▲◎" and not flat.endswith("題"); continue
        q = re.match(rf"^{want}(?:\s?\.\s*|\s+(?=\(A\)))(.*)$", t)
        if q and g is not None:
            cur = dict(n=want, text=[q[1]] if q[1] else []); g["qs"].append(cur); want += 1; note = False; continue
        if note:   # 題型說明換行的部分
            if re.search(r"[\u4e00-\u9fff]", t) and not re.search(r"[A-Za-z]{4}", t): continue
            note = False
        if g is None or t.startswith("說明"): continue
        if cur: cur["text"].append(t); continue
        if g["kind"] in ("fill", "structure") and (re.match(r"^\([A-J]\)", t) or g["shared"]): g["shared"].append(t); continue
        g["lines"].append(dict(l, t=t))
        if g["kind"] in ("fill", "structure") and g["range"]: want = g["range"][1] + 1
    out = []
    for g in groups:
        L, paras = g["lines"], []
        left = min((l["x"] for l in L), default=0)
        talk = sum(bool(SPEAKER.match(l["t"])) for l in L) > 2   # 對話換行會內縮，不是新段落
        for i, l in enumerate(L):
            prev = L[i - 1] if i else None
            step = l["y"] - prev["y"] if prev and prev["p"] == l["p"] else None
            usual = sorted(b["y"] - a["y"] for a, b in zip(L, L[1:]) if a["p"] == b["p"])
            usual = usual[len(usual) // 2] if usual else 15
            if not paras or (not talk and l["x"] > left + 8 and prev["x"] <= left + 8) or (step and step > usual * 1.3): paras.append([])
            paras[-1].append(l["t"])
        shared = options(join(g["shared"])) if g["shared"] else []
        if shared and not g["qs"]: g["qs"] = [dict(n=n, text=[]) for n in range(g["range"][0], g["range"][1] + 1)]
        qs = []
        for q in g["qs"]:
            text = join(q["text"]); at = re.search(r"\([A-J]\)", text)
            stem, opts = (text[:at.start()].strip(), options(text[at.start():])) if at else (text, [])
            qs.append(dict(n=q["n"], stem=stem, options=opts, answer="ABCDEFGHIJ".find(key.get(q["n"], "?"))))
        passage = "\n\n".join(join(x) for x in paras) or None
        out.append(dict(section=g["section"], kind=g["kind"], passage=passage, shared=shared or None, questions=qs))
    return out

def finish(p, groups, fix):
    """套用校對、把註解移到文章最後、空格寫成 ⟨n⟩，變成 App 的格式"""
    skip = fix["略過"].get(p["id"], {}); whole = fix["文章"].get(p["id"], {}); edits = [[a, b, 0] for a, b in fix["改"].get(p["id"], [])]
    out = []
    for g in groups:
        notes = []
        def clean(s):
            for m in GLOSS.finditer(s): notes.append(re.sub(r"\s+", " ", m[1]).strip())
            return re.sub(r"[\ue000-\uf8ff]", "", GLOSS.sub("", s)).strip(" ")
        first = g["questions"][0]["n"]
        text = clean(whole.get(str(first)) or g["passage"] or "").strip()
        if text and not any(q["stem"] for q in g["questions"]) and g["kind"] == "reading": g["kind"] = "cloze"
        if g["kind"] in ("cloze", "fill", "structure"):
            for q in g["questions"]:
                if f"⟨{q['n']}⟩" not in text: text = re.sub(rf"(?<![\d,$.:/-]){q['n']}(?![\d:%/-]|,\d)", f"⟨{q['n']}⟩", text, count=1)
        for q in g["questions"]:
            if g["kind"] == "dialog": q["stem"] = re.sub(r"______ ?\.(?=\n|$)", "______", q["stem"])   # 空格後面有看不見的句點
            q["stem"] = clean(q["stem"]); q["options"] = [clean(o) for o in q["options"]]
        for e in edits:
            if e[0] in text: text = text.replace(e[0], e[1]); e[2] = 1
        for q in g["questions"]:   # 不收的空格直接填上答案
            if str(q["n"]) in skip and f"⟨{q['n']}⟩" in text: text = text.replace(f"⟨{q['n']}⟩", q["options"][q["answer"]])
        notes = [n for i, n in enumerate(notes) if n not in notes[:i]]
        if p["exam"] == "cap": g["section"] = {"vocab": "單題", "reading": "閱讀題組", "cloze": "克漏字"}[g["kind"]]
        qs = [q for q in g["questions"] if str(q["n"]) not in skip]
        if text and notes: text += "\n\n註：" + "、".join(notes)
        if qs: out.append(dict(section=g["section"], kind=g["kind"], passage=text or None, shared=g["shared"], questions=qs))
    left = [a for a, _, used in edits if not used]
    if left: sys.exit(f"{p['id']}：校對.json 有對不到的修正 {left}")
    unused = (set(whole) - {str(g["questions"][0]["n"]) for g in groups}) | (set(skip) - {str(q["n"]) for g in groups for q in g["questions"]})
    if unused: sys.exit(f"{p['id']}：校對.json 有對不到的題號 {sorted(unused)}")
    for g in out:
        for q in g["questions"]:
            n = len(g["shared"] or q["options"])
            if not (n >= 4 and 0 <= q["answer"] < n and all(g["shared"] or q["options"])): sys.exit(f"{p['id']} 第 {q['n']} 題：選項或答案不完整")
            if g["kind"] in ("cloze", "fill", "structure") and f"⟨{q['n']}⟩" not in g["passage"]: sys.exit(f"{p['id']} 第 {q['n']} 題：文章裡沒有空格")
    title = {"gsat": "學年度學測英文", "tve": "學年度統測英文", "cap": "年會考英語"}[p["exam"]]
    exam = dict(year=p["year"], title=f"{p['year']} {title}", groups=out)
    if p["exam"] == "gsat": return json.loads(re.sub("[‹›]", "", json.dumps(exam, ensure_ascii=False)))
    return dict(exam=p["exam"], **exam)

def build(p):
    return finish(p, parse(p), json.load(open(os.path.join(HERE, "校對.json"), encoding="utf-8")))

if __name__ == "__main__":
    papers = json.load(open(os.path.join(HERE, "來源.json"), encoding="utf-8"))["papers"]
    if sys.argv[1:]:
        json.dump([build(p) for p in papers if p["id"] in sys.argv[1:]], sys.stdout, ensure_ascii=False, separators=(",", ":")); sys.exit()
    targets = [os.path.join(HERE, "../..", f) for f in ("ios/JuanGo/exams.json", "android/assets/exams.json")]
    kept = {f"gsat-{e['year']}": e for e in json.load(open(targets[0], encoding="utf-8")) if not e.get("exam") and e["year"] in (113, 114, 115)}
    with ProcessPoolExecutor(3) as pool:
        made = dict(zip([p["id"] for p in papers if p["id"] not in kept], pool.map(build, [p for p in papers if p["id"] not in kept])))
    exams = [kept.get(p["id"]) or made[p["id"]] for p in papers]
    for t in targets:
        with open(t, "w", encoding="utf-8") as f: json.dump(exams, f, ensure_ascii=False, separators=(",", ":"))
    for e in exams: print(e["title"], sum(len(g["questions"]) for g in e["groups"]), "題")
