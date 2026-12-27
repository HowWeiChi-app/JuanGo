#!/usr/bin/env python3
"""把 words.json、exams.json 相對於「使用者手上版本」的修改做成線上修正檔。
  python3 tools/content/發布修正.py <git 版本> ["更新項目"] [--覆蓋]     例：python3 tools/content/發布修正.py 66ff84a
<git 版本> 是目前上架版 App 內建的那份字典。結果：
  tools/content/patch.json  上傳 CloudKit（record type ContentPatch、record name latest、version、size、summary、data）
  tools/content/patch.sql   在 Supabase SQL Editor 執行（Android）
同一份也會放進兩端 App（content_patch.json），之後發的新版直接附帶。
修正檔是累積的：保留之前的 patch.json 一起提交，版本號自動加一。"""
import json, os, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "../..")
FIELDS = ["ipa", "pos", "zh", "def", "ex", "exZh", "ex2", "ex2Zh", "lv"]

def build(base, now, previous):
    old = {e["w"]: e for e in reversed(base)}
    entries = {p["w"]: p for p in previous.get("entries", [])}
    changed = False
    for e in {e["w"]: e for e in reversed(now)}.values():
        w, b, p = e["w"], old.get(e["w"]), entries.get(e["w"])
        if b is None:   # 新增的字：整筆帶上
            new = {"w": w, "set": {f: e[f] for f in FIELDS if f in e}}
        else:
            fields = [f for f in FIELDS if e.get(f) != b.get(f) or (p and f in p["set"])]
            if not fields: continue
            was = (p or {}).get("was") or {}
            new = {"w": w, "set": {f: e.get(f, "") for f in fields}, "was": {}}
            for f in fields:
                seen = was.get(f, []) + [b.get(f, "")] + ([p["set"][f]] if p and f in p["set"] else [])
                new["was"][f] = [v for i, v in enumerate(seen) if v != e.get(f, "") and v not in seen[:i]]
        if new != p: entries[w], changed = new, True
    if not changed: return None
    return {"version": previous.get("version", 0) + 1, "entries": list(entries.values())}

def build_exams(base, now, previous):
    """回傳 (要放進修正檔的整年考古題, 有沒有新的修改)；有修改的年份 rev 加一，也寫進 now。"""
    old = {e["year"]: e for e in base if not e.get("exam")}
    out = {e["year"]: e for e in previous}
    body = lambda e: {k: v for k, v in e.items() if k != "rev"} if e else None
    changed = False
    for e in now:
        if e.get("exam"): continue   # 1.1.0 以前的 App 只用年份認考卷，統測、會考放進來會蓋掉同一年的學測；跟著 App 更新
        y, p = e["year"], out.get(e["year"])
        if body(e) == body(p) or (p is None and body(e) == body(old.get(y))): continue
        e["rev"] = max(x.get("rev", 0) for x in (e, p or {}, old.get(y, {}))) + 1
        out[y], changed = dict(e), True
    return list(out.values()), changed

def main(ref, note="", overwrite=False):
    def base(path):
        return json.loads(subprocess.run(["git", "-C", ROOT, "show", f"{ref}:{path}"], check=True, capture_output=True).stdout)
    def read(path):
        return json.load(open(os.path.join(ROOT, path), encoding="utf-8"))
    def dump(path, value):
        with open(path, "w", encoding="utf-8") as f: json.dump(value, f, ensure_ascii=False, separators=(",", ":"))
    out = os.path.join(HERE, "patch.json")
    previous = json.load(open(out, encoding="utf-8")) if os.path.exists(out) else {}
    words = build(base("ios/JuanGo/words.json"), read("ios/JuanGo/words.json"), previous)
    papers = read("ios/JuanGo/exams.json")
    exams, exams_changed = build_exams(base("ios/JuanGo/exams.json"), papers, previous.get("exams", []))
    if not words and not exams_changed: return print("沒有新的修改")
    patch = {"version": previous.get("version", 0) + 1,
             "entries": words["entries"] if words else previous.get("entries", []), "exams": exams}
    # --覆蓋：已存單字的例句（換一句換過的也是）全部換一次；沒加就沿用上次的號碼
    reset = patch["version"] if overwrite else previous.get("reset", 0)
    if reset: patch["reset"] = reset
    if exams_changed:   # rev 寫回內建的考古題，下一版 App 才不會被舊修正檔蓋掉
        for path in ("ios/JuanGo/exams.json", "android/assets/exams.json"): dump(os.path.join(ROOT, path), papers)
    dump(out, patch)
    # 下一版 App 直接附帶這一份
    for path in ("ios/JuanGo/content_patch.json", "android/assets/content_patch.json"): dump(os.path.join(ROOT, path), patch)
    size = os.path.getsize(out)
    # 詢問下載的視窗顯示的項目：可以用第二個參數自己寫
    items = [f"{len(patch['entries'])} 個單字的內容"] if patch["entries"] else []
    if exams: items.append("、".join(str(e["year"]) for e in exams) + " 年考古題")
    summary = note or "更新" + "、".join(items)
    quote = lambda v: json.dumps(v, ensure_ascii=False).replace("'", "''")
    with open(os.path.join(HERE, "patch.sql"), "w", encoding="utf-8") as f:
        f.write("insert into public.juango_content_patch (version, size, summary, entries, exams) values "
                f"({patch['version']}, {size}, '{summary.replace(chr(39), chr(39) * 2)}', '{quote(patch['entries'])}'::jsonb, '{quote(exams)}'::jsonb);\n")
    print(f"版本 {patch['version']}：{len(patch['entries'])} 個字、{len(exams)} 年考古題，{os.path.getsize(out) // 1024} KB")
    print(f"CloudKit 欄位：version={patch['version']}  size={size}  summary={summary}")

if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "--覆蓋"]
    if len(args) not in (1, 2): raise SystemExit(__doc__)
    main(*args, overwrite="--覆蓋" in sys.argv)
