"""把 Chunker 模型（.mlpackage 的三個檔案）寫到 CloudKit 正式環境，App 在設定開啟 Chunker 時才下載。
一個檔案一筆紀錄（record type ContentPatch，只有 data 一個 Asset 欄位）：
  chunker-manifest → Manifest.json
  chunker-model    → Data/com.apple.CoreML/model.mlmodel
  chunker-weights  → Data/com.apple.CoreML/weights/weight.bin
欄位 version（三筆相同）、size、summary（檔案在 .mlpackage 裡的路徑）。
用法：python3 upload_model.py <PhraseModel.mlpackage> <版本> [--yes]；沒加 --yes 只讀現況。
金鑰同 tools/wordwar/upload_update.py（~/.config/juango/cloudkit_key.pem、cloudkit_key_id）。"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "wordwar"))
from upload_update import call, curl  # noqa: E402

TYPE = "ContentPatch"
FILES = {
    "chunker-manifest": "Manifest.json",
    "chunker-model": "Data/com.apple.CoreML/model.mlmodel",
    "chunker-weights": "Data/com.apple.CoreML/weights/weight.bin",
}


def current():
    out = {}
    r = call("/records/lookup", {"records": [{"recordName": n} for n in FILES], "desiredKeys": ["version", "size", "summary"]})
    for rec in r.get("records", []):
        if "fields" in rec:
            out[rec["recordName"]] = {k: v["value"] for k, v in rec["fields"].items()}
    return out


if __name__ == "__main__":
    package, version = Path(sys.argv[1]), int(sys.argv[2])
    files = {name: package / rel for name, rel in FILES.items()}
    for p in files.values():
        if not p.is_file():
            sys.exit(f"找不到 {p}")
    try:
        old = current()
    except SystemExit as e:
        if "NOT_FOUND" not in str(e):
            raise
        old = {}
    print("雲端現在：", old or "（還沒有）")
    print("要寫入：", {n: {"version": version, "size": p.stat().st_size, "summary": FILES[n]} for n, p in files.items()})
    if any(v.get("version", 0) >= version for v in old.values()):
        sys.exit("版本沒有比雲端大")
    if "--yes" not in sys.argv:
        sys.exit("（只讀，加 --yes 才寫入）")
    ops = []
    for name, p in files.items():
        data = p.read_bytes()
        token = call("/assets/upload", {"tokens": [{"recordName": name, "recordType": TYPE, "fieldName": "data"}]})["tokens"][0]
        receipt = curl(token["url"], data, ["Content-Type: application/octet-stream"])["singleFile"]
        fields = {"version": {"value": version}, "size": {"value": len(data)}, "summary": {"value": FILES[name]}, "data": {"value": receipt}}
        ops.append({"operationType": "forceUpdate", "record": {"recordName": name, "recordType": TYPE, "fields": fields}})
        print("已上傳", name, len(data))
    call("/records/modify", {"operations": ops})   # 三筆一起寫，App 不會讀到一半新一半舊
    print("寫入後：", current())
