"""把字庫戰爭更新包寫到 CloudKit 正式環境（紀錄 ContentPatch / word-war，只動這一筆）。
用法：python3 upload_update.py 檔案 版本 "說明" [--yes]；沒加 --yes 只讀現況。
需要 ~/.config/juango/cloudkit_key.pem（私鑰）和 cloudkit_key_id（Console 給的 Key ID）。"""
import base64, datetime, hashlib, json, subprocess, sys, tempfile
from pathlib import Path

CONF = Path.home() / ".config/juango"
BASE = "/database/1/iCloud.me.howweichi.juango/production/public"
HOST = "https://api.apple-cloudkit.com"
NAME, TYPE = "word-war", "ContentPatch"   # build 5 起讀這一筆；舊的 "wordwar" 留給 build 1～4，不動


def call(path, payload):
    body = json.dumps(payload).encode()
    date = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    message = f"{date}:{base64.b64encode(hashlib.sha256(body).digest()).decode()}:{BASE}{path}"
    sig = subprocess.run(["openssl", "dgst", "-sha256", "-sign", str(CONF / "cloudkit_key.pem")],
                         input=message.encode(), capture_output=True, check=True).stdout
    headers = ["X-Apple-CloudKit-Request-KeyID: " + (CONF / "cloudkit_key_id").read_text().strip(),
               "X-Apple-CloudKit-Request-ISO8601Date: " + date,
               "X-Apple-CloudKit-Request-SignatureV1: " + base64.b64encode(sig).decode(),
               "Content-Type: text/plain"]
    return curl(HOST + BASE + path, body, headers)


def curl(url, body, headers=()):
    with tempfile.NamedTemporaryFile() as f:
        f.write(body); f.flush()
        args = ["curl", "-sS", "-X", "POST", "--data-binary", "@" + f.name]
        for h in headers: args += ["-H", h]
        out = subprocess.run(args + [url], capture_output=True, check=True).stdout
    reply = json.loads(out)
    errors = [r for r in [reply, *reply.get("records", [])] if "serverErrorCode" in r]
    if errors: sys.exit(f"CloudKit 錯誤：{errors[0]['serverErrorCode']} {errors[0].get('reason', '')}")
    return reply


def current():
    try:
        r = call("/records/lookup", {"records": [{"recordName": NAME}]})["records"][0]
    except SystemExit as e:
        if "NOT_FOUND" not in str(e): raise
        return {"version": 0}   # 還沒有這一筆：第一次上傳會建立
    return {k: v["value"] for k, v in r["fields"].items() if k != "data"}


def delete(name):
    """刪掉一筆紀錄（刪除要帶 recordChangeTag，所以先查）"""
    tag = call("/records/lookup", {"records": [{"recordName": name}]})["records"][0]["recordChangeTag"]
    return call("/records/modify", {"operations": [{"operationType": "delete", "record": {"recordName": name, "recordChangeTag": tag}}]})


if __name__ == "__main__":
    if sys.argv[1] == "--delete":   # python3 upload_update.py --delete 紀錄名 --yes
        if "--yes" not in sys.argv: sys.exit("（加 --yes 才刪除）")
        sys.exit(print("已刪除：", delete(sys.argv[2])["records"][0]))
    path, version, summary = Path(sys.argv[1]), int(sys.argv[2]), sys.argv[3]
    data = path.read_bytes()
    json.loads(data)
    old = current()
    print("雲端現在：", old)
    print("要寫入：", {"version": version, "size": len(data), "summary": summary})
    if version <= old["version"]: sys.exit("版本沒有比雲端大，已下載的人收不到")
    if "--yes" not in sys.argv: sys.exit("（只讀，加 --yes 才寫入）")
    token = call("/assets/upload", {"tokens": [{"recordName": NAME, "recordType": TYPE, "fieldName": "data"}]})["tokens"][0]
    receipt = curl(token["url"], data, ["Content-Type: application/octet-stream"])["singleFile"]   # 沒指定會被 400
    fields = {"version": {"value": version}, "size": {"value": len(data)}, "summary": {"value": summary}, "data": {"value": receipt}}
    call("/records/modify", {"operations": [{"operationType": "forceUpdate", "record": {"recordName": NAME, "recordType": TYPE, "fields": fields}}]})
    print("寫入後：", current())
