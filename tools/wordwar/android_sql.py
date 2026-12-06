"""把 make_update.py 產生的更新檔變成 Android 用的 SQL（supabase/37_字庫戰爭更新包.sql 的表）。
用法：python3 android_sql.py wordwar_update.json "更新說明" > 輸出.sql，再自己貼到 Supabase 執行。"""
import json, sys
from pathlib import Path

raw = Path(sys.argv[1]).read_text()
pack = json.loads(raw)
summary = sys.argv[2] if len(sys.argv) > 2 else ""
q = lambda s: "'" + s.replace("'", "''") + "'"
print(f"insert into public.juango_wordwar_pack (version, data, size, summary) values ({pack['version']}, {q(raw)}::jsonb, {len(raw.encode())}, {q(summary)})")
print("on conflict (version) do update set data = excluded.data, size = excluded.size, summary = excluded.summary;")
