-- 資料表依 App 分類，一眼看出每張表屬於誰。可以重跑。
--   · 管理.資料表：App、資料表、說明、筆數、大小（Table Editor 選 schema「管理」就看得到）
--   · 每張表的說明前面加上 [捲字]／[共用]／[官網]／[系統]（Table Editor 的表格說明也看得到）
-- 新增表時在 管理.資料表_app() 加一行；零記或校板有自己的表時用 [零記]、[校板]。

create or replace function 管理.資料表_app(t text) returns text
language sql immutable as $$
  select case
    when t in ('entitlements', 'user_subscriptions') then '共用'
    when t like 'beta\_%' or t like 'promo\_%' or t = 'contact_messages' then '官網'
    when t = 'storage_trash' then '系統'
    else '捲字'
  end
$$;

create or replace view 管理.資料表 as
select 管理.資料表_app(c.relname) as "App",
       c.relname                  as "資料表",
       regexp_replace(coalesce(obj_description(c.oid), ''), '^\[[^]]*\] ?', '') as "說明",
       (xpath('/row/c/text()', query_to_xml(format('select count(*) c from public.%I', c.relname), false, true, '')))[1]::text::int as "筆數",
       pg_size_pretty(pg_total_relation_size(c.oid)) as "大小"
from pg_class c
where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p')
order by 1, 2;
revoke all on 管理.資料表 from public, anon, authenticated;

do $$
declare r record;
begin
  for r in select c.relname t, regexp_replace(coalesce(obj_description(c.oid), ''), '^\[[^]]*\] ?', '') d,
                  case c.relname
                    when 'juango_battle_bot_flags' then '疑似外掛的對戰紀錄（見 管理.外掛偵測）'
                    when 'beta_applicants' then '測試版下載申請者'
                    when 'beta_tokens' then '測試版一次性下載連結（只存雜湊）'
                    when 'beta_hits' then '測試版下載頁的 IP 次數上限'
                    when 'beta_downloads' then '舊的測試版下載紀錄'
                    when 'beta_signups' then '舊的測試版申請'
                    when 'contact_messages' then '官網聯絡表單的訊息（保留一年）'
                    when 'juango_quota_over' then '免費版超過 1000 字的寬限期和提醒信進度'
                    when 'storage_trash' then '等著從 Storage 刪掉的檔案'
                  end fallback
             from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') loop
    execute format('comment on table public.%I is %L', r.t, '[' || 管理.資料表_app(r.t) || '] ' || coalesce(nullif(r.d, ''), r.fallback, ''));
  end loop;
end $$;
