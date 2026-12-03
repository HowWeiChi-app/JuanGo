-- 捲字的資料表一律改成 juango_ 開頭（資料不動）。可以重跑；新資料庫沒有舊表名，跑了等於沒事。
-- 在舊資料庫上重跑 01～28 任何一個檔案之前，要先跑過這個，不然會多建出空表。
-- 表改名後，檢視、權限規則、觸發器、外鍵會自動跟著；只有函式內文是用名字找表，這裡一起改寫。

do $$
declare
  names constant text := 'ai_usage|battle_badges|battle_banned_words|battle_blocks|battle_bot_flags|battle_bot_ratings|battle_bot_removed|battle_bot_resets|battle_bot_sim_days|battle_friends|battle_invites|battle_locked_names|battle_matches|battle_players|battle_queue|battle_ratings|battle_rounds|battle_rules|battle_snapshots|battle_tier_stats|battle_unlimited|battle_word_stats|battle_words|books|dev_builds|dev_reports|dev_testers|lessons|nickname_reports|pages|quota_over|shared_lists|user_backups|word_reports';
  t text; f record; old text; new text;
begin
  foreach t in array string_to_array(names, '|') loop
    if to_regclass('public.' || t) is not null then
      execute format('alter table public.%I rename to %I', t, 'juango_' || t);
    end if;
  end loop;

  for f in select p.oid from pg_proc p
            where p.pronamespace in ('public'::regnamespace, '管理'::regnamespace) and p.prokind = 'f'
              and p.proname <> 'audit_reason'  -- 下面單獨處理（舊的異動紀錄還是舊表名）
              and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e') loop
    old := pg_get_functiondef(f.oid);
    new := replace(old, 'textbook-pages', chr(1));  -- 儲存桶名稱不是表
    new := regexp_replace(new, '\m(into|table)(\s+(?:public\.)?)(' || names || ')\M', '\1\2juango_\3', 'gi');
    new := regexp_replace(new, '\m(' || names || ')\M(?!\()', 'juango_\1', 'g');  -- 後面接 ( 的是函式呼叫
    new := regexp_replace(new, '([0-9] )juango_', '\1', 'g');  -- 錯誤訊息裡的「3 pages」
    new := replace(new, chr(1), 'textbook-pages');
    if new <> old then execute new; end if;
  end loop;

  old := pg_get_functiondef('管理.audit_reason'::regproc);
  if position('public.juango_' in old) = 0 then
    new := regexp_replace(old, '\ma\.tbl\M', 'replace(a.tbl, ''public.juango_'', ''public.'')', 'g');
    execute new;
  end if;
end $$;
