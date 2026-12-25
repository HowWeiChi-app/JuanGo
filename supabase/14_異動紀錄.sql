-- 資料庫異動紀錄：誰（帳號、角色、IP）在什麼時候新增、修改或刪除了哪張表的哪一列。
-- 只記「哪一列、改了哪些欄位」，不存內容，省空間也不會多一份個資。
-- 看紀錄：Table Editor → schema「管理」→「異動紀錄」；可疑的在「可疑異動」。
-- 紀錄保留 30 天（cloud_cleanup 每天清）。在 SQL Editor 執行整個檔案；重跑沒關係。
--
-- 不記的表：電腦玩家積分、配對佇列、每題作答、單字和段位統計（遊戲本身每秒都在改，量太大）；
-- juango_battle_matches 只記新增和刪除（對戰進行中會一直更新狀態）。

create table if not exists 管理.audit_log (
  id       bigserial primary key,
  at       timestamptz not null default now(),
  tbl      text not null,
  op       text not null,            -- INSERT / UPDATE / DELETE
  user_id  uuid,                     -- 呼叫的帳號（auth.uid()）；後台或排程是 null
  role     text,                     -- anon / authenticated / service_role / postgres（後台）
  db_user  text,                     -- 實際寫入的資料庫角色：App 走函式時是函式擁有者，直接打 REST 寫表才是 anon／authenticated
  ip       text,
  row_key  text,                     -- 那一列的 id、user_id 或代碼
  changed  text[]                    -- UPDATE 改到的欄位
);
alter table 管理.audit_log add column if not exists db_user text;
alter table 管理.audit_log add column if not exists via text;   -- 'adm'：開發者從捲字 Adm 做的
create index if not exists audit_log_at on 管理.audit_log (at desc);
revoke all on 管理.audit_log from public, anon, authenticated;
revoke all on sequence 管理.audit_log_id_seq from public, anon, authenticated;

-- 分辨「開發者從捲字 Adm 做的」和「有人拿到伺服器金鑰」：admin-data、beta-admin 會多帶一個暗號（x-adm-proof），
-- 這裡只存它的 SHA-256。拿到伺服器金鑰的人叫同樣的函式也沒有暗號，照樣通知；沒設定就全部照樣通知。
-- 設定或更換：產生一個亂數，存成 Edge Function 的 secret ADM_AUDIT_KEY，再把雜湊寫進來：
--   insert into 管理.adm_proof (hash) values ('<sha256>') on conflict (id) do update set hash = excluded.hash;
create table if not exists 管理.adm_proof (id int primary key default 1 check (id = 1), hash text not null);
revoke all on 管理.adm_proof from public, anon, authenticated, service_role;

-- 寫入用：security definer，一般角色碰不到 audit_log 也寫得進去
create or replace function 管理.audit_write(p_tbl text, p_op text, p_db_user text, p_key text, p_cols text[]) returns void
language plpgsql security definer set search_path = public as $$
declare
  claims jsonb := nullif(current_setting('request.jwt.claims', true), '')::jsonb;
  headers jsonb := nullif(current_setting('request.headers', true), '')::jsonb;
begin
  insert into 管理.audit_log (tbl, op, user_id, role, db_user, ip, row_key, changed, via)
  values (p_tbl, p_op, nullif(claims->>'sub', '')::uuid, coalesce(claims->>'role', p_db_user), p_db_user,
          nullif(split_part(coalesce(headers->>'x-forwarded-for', headers->>'x-real-ip', ''), ',', 1), ''),
          p_key, p_cols,
          case when claims->>'role' = 'service_role' and headers ? 'x-adm-proof' and exists (
            select 1 from 管理.adm_proof where hash = encode(sha256(convert_to(headers->>'x-adm-proof', 'UTF8')), 'hex')) then 'adm' end);
end $$;

-- 觸發器本身不是 security definer，才看得到實際寫入的角色（current_user）。
-- 出任何錯都不擋原本的寫入：紀錄寫不進去，App 照常運作。
create or replace function 管理.audit() returns trigger
language plpgsql as $$
declare
  o jsonb;
  n jsonb;
  r jsonb;
  cols text[];
begin
  o := case when tg_op <> 'INSERT' then to_jsonb(old) end;
  n := case when tg_op <> 'DELETE' then to_jsonb(new) end;
  r := coalesce(n, o);
  if tg_op = 'UPDATE' then
    select array_agg(k order by k) into cols from jsonb_each(n) e(k, v) where o->k is distinct from v;
    -- 只是更新時間或「最後上線」就不記
    if cols is null or cols <@ array['updated_at', 'last_seen', 'seen_at'] then return null; end if;
  end if;
  perform 管理.audit_write(tg_table_schema || '.' || tg_table_name, tg_op, current_user::text,
                          coalesce(r->>'id', r->>'code', r->>'user_id', r->>'term', r->>'name'), cols);
  return null;
exception when others then
  return null;
end $$;

grant usage on schema 管理 to anon, authenticated, service_role, supabase_auth_admin;
revoke all on function 管理.audit_write(text, text, text, text, text[]) from public;
grant execute on function 管理.audit_write(text, text, text, text, text[]) to anon, authenticated, service_role, supabase_auth_admin;

do $$
declare t text;
begin
  foreach t in array array[
    'juango_ai_usage', 'juango_battle_badges', 'juango_battle_banned_words', 'juango_battle_blocks', 'juango_battle_bot_removed', 'juango_battle_friends',
    'juango_battle_invites', 'juango_battle_locked_names', 'juango_battle_players', 'juango_battle_ratings', 'juango_battle_rules', 'juango_battle_snapshots',
    'juango_battle_unlimited', 'juango_battle_words', 'juango_book_catalog', 'juango_book_submissions', 'juango_group_lists', 'juango_group_members', 'juango_groups', 'juango_books', 'juango_dev_reports', 'juango_dev_testers', 'entitlements', 'juango_lessons',
    'juango_nickname_reports', 'juango_pages', 'promo_campaigns', 'promo_claims', 'promo_codes', 'promo_hits', 'juango_shared_lists',
    'juango_user_backups', 'user_subscriptions', 'juango_word_reports']
  loop
    if to_regclass('public.' || t) is null then continue; end if;
    execute format('drop trigger if exists audit on public.%I', t);
    execute format('create trigger audit after insert or update or delete on public.%I for each row execute function 管理.audit()', t);
  end loop;
end $$;

drop trigger if exists audit on public.juango_battle_matches;
create trigger audit after insert or delete on public.juango_battle_matches for each row execute function 管理.audit();

-- 新註冊和刪除的帳號
drop trigger if exists juango_audit on auth.users;
create trigger juango_audit after insert or delete on auth.users for each row execute function 管理.audit();

-- 中文檢視表
create or replace view 管理.異動紀錄 as
select a.at                       as "時間",
       a.tbl                      as "資料表",
       case a.op when 'INSERT' then '新增' when 'UPDATE' then '修改' else '刪除' end as "動作",
       coalesce(upper(p.pid), case when a.user_id is null then null else '（沒有對戰資料）' end) as "使用者 ID",
       p.name                     as "暱稱",
       case when a.via = 'adm' then '捲字 Adm' else case a.role when 'anon' then '沒登入' when 'authenticated' then '登入的使用者'
                   when 'service_role' then '伺服器金鑰' else '後台／排程（' || a.role || '）' end end as "身分",
       a.ip                       as "IP",
       a.row_key                  as "哪一列",
       array_to_string(a.changed, '、') as "改了哪些欄位"
from 管理.audit_log a
left join public.juango_battle_players p on p.user_id = a.user_id
order by a.at desc;

-- 可疑異動：照 App 的設計不該發生的事
--  · 沒登入的人改了單字回報以外的東西
--  · 不經過函式、直接寫 Pro、開發帳號、方案、兌換碼、對戰不限場、規則、單字庫（這些只有後台和伺服器函式能改，
--    出現就表示權限有漏洞）
--  · 用伺服器金鑰（service_role）改東西：App 和網站都沒有這把，出現就表示金鑰外流（AI 用量、商店訂閱、自動審核這些函式的新增和修改，
--    還有開發者從捲字 Adm 做的除外；一次動到超過 200 列還是會通知）
--  · 一個帳號或 IP 在 10 分鐘內改超過 200 次
create or replace function 管理.audit_reason(a 管理.audit_log) returns text
language sql immutable as $$
  select case
    when a.tbl = '快照' then '今天的資料庫快照沒有跑成功（44_快照.sql）'
    when replace(a.tbl, 'public.juango_', 'public.') = 'public.battle_bot_flags' and a.op = 'INSERT' then '疑似對戰外掛（15_外掛偵測.sql）'
    when a.role = 'anon' and replace(a.tbl, 'public.juango_', 'public.') <> 'public.word_reports' then '沒登入卻改了資料'
    when a.db_user in ('anon', 'authenticated') and replace(a.tbl, 'public.juango_', 'public.') in ('public.entitlements', 'public.dev_testers',
         'public.user_subscriptions', 'public.promo_codes', 'public.promo_campaigns', 'public.promo_claims',
         'public.battle_unlimited', 'public.battle_rules', 'public.battle_words', 'public.battle_banned_words',
         'public.battle_ratings', 'public.battle_players')
         then '直接改了只有後台和伺服器函式能改的表'
    when a.role = 'service_role' and a.via = 'adm' then null
    -- AI 函式每次呼叫都記用量，是日常寫入；刪除仍然通知
    when a.role = 'service_role' and a.op in ('INSERT', 'UPDATE')
         and replace(a.tbl, 'public.juango_', 'public.') = 'public.ai_usage' then null
    -- 商店購買、續訂由 juango_store_apply 寫入（security definer，db_user 是 postgres）；
    -- 拿金鑰直接寫表 db_user 會是 service_role，照樣通知，刪除也是
    when a.role = 'service_role' and a.db_user = 'postgres' and a.op in ('INSERT', 'UPDATE')
         and a.tbl = 'public.user_subscriptions' then null
    -- 自動處理和後台按鈕都經過函式（56_申請自動化.sql、55_名稱掃描.sql）：開測試版 Pro、審課本投稿、活動的申請和審核、換掉不雅名稱
    when a.role = 'service_role' and a.db_user = 'postgres' and a.op in ('INSERT', 'UPDATE')
         and replace(a.tbl, 'public.juango_', 'public.') in ('public.entitlements', 'public.book_submissions', 'public.promo_claims',
             'public.promo_hits', 'public.promo_codes', 'public.battle_players', 'public.battle_locked_names') then null
    when a.role = 'service_role' then '用了伺服器金鑰'
  end
$$;

create or replace view 管理.可疑異動 as
with burst as (
  select coalesce(user_id::text, ip) who, date_trunc('minute', at) - (extract(minute from at)::int % 10) * interval '1 minute' slot, count(*) n
  from 管理.audit_log where coalesce(user_id::text, ip) <> '' group by 1, 2 having count(*) > 200
)
select a.at as "時間", 管理.audit_reason(a) as "原因", a.tbl as "資料表",
       case a.op when 'INSERT' then '新增' when 'UPDATE' then '修改' else '刪除' end as "動作",
       upper(p.pid) as "使用者 ID", p.name as "暱稱", a.role as "身分", a.ip as "IP", a.row_key as "哪一列"
from 管理.audit_log a left join public.juango_battle_players p on p.user_id = a.user_id
where 管理.audit_reason(a) is not null
union all
select s.slot, '10 分鐘內改了 ' || s.n || ' 次', null, null, upper(p.pid), p.name, null,
       case when p.user_id is null then s.who end, null
from burst s left join public.juango_battle_players p on p.user_id::text = s.who
order by 1 desc;

revoke all on all tables in schema 管理 from public, anon, authenticated;

comment on table 管理.audit_log is '資料庫異動紀錄（只記哪一列、改了哪些欄位，不存內容），保留 30 天';

-- ------------------------------------------------------------------ Email 通知
-- 每 10 分鐘（pg_cron → Edge Function audit-alert）檢查一次，有可疑異動才寄信到 ALERT_EMAIL
-- （沒設就寄到 GMAIL_USER）。一般的異動不寄，到「管理 › 異動紀錄」看。
create table if not exists 管理.audit_alert_state (
  id        int primary key default 1 check (id = 1),
  last_id   bigint not null default 0,
  last_sent timestamptz
);
insert into 管理.audit_alert_state (last_id) select coalesce(max(id), 0) from 管理.audit_log on conflict (id) do nothing;
revoke all on 管理.audit_alert_state from public, anon, authenticated;

-- Edge Function 用 service role 呼叫：看上次之後的所有新異動，只回可疑的（最多 100 列），游標一律往前移。
-- 3 分鐘內叫第二次就回 null。可疑＝管理.audit_reason 判斷的，加上同一個帳號或 IP 這段時間改超過 200 次。
create or replace function public.audit_alert_take() returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  s 管理.audit_alert_state;
  top bigint;
  rows jsonb;
  bursts jsonb;
begin
  select * into s from 管理.audit_alert_state where id = 1 for update;
  if s.last_sent > now() - interval '3 minutes' then return null; end if;
  select max(id) into top from 管理.audit_log where id > s.last_id;
  update 管理.audit_alert_state set last_id = coalesce(top, s.last_id), last_sent = now() where id = 1;
  if top is null then return jsonb_build_object('rows', '[]'::jsonb, 'bursts', '[]'::jsonb); end if;
  select coalesce(jsonb_agg(x order by x->>'at'), '[]') into rows from (
    select jsonb_build_object(
             'at', to_char(a.at at time zone 'Asia/Taipei', 'MM-DD HH24:MI:SS'),
             'tbl', a.tbl, 'op', a.op, 'id', upper(p.pid), 'name', p.name, 'role', a.role, 'ip', a.ip,
             'row', a.row_key, 'changed', array_to_string(a.changed, '、'), 'reason', 管理.audit_reason(a)) x
    from 管理.audit_log a left join juango_battle_players p on p.user_id = a.user_id
    where a.id > s.last_id and a.id <= top and 管理.audit_reason(a) is not null
    order by a.id limit 100) y;
  select coalesce(jsonb_agg(jsonb_build_object('id', upper(p.pid), 'name', p.name, 'ip', case when p.user_id is null then b.who end, 'n', b.n)), '[]')
    into bursts
  from (select coalesce(user_id::text, ip) who, count(*) n from 管理.audit_log
        where id > s.last_id and id <= top and coalesce(user_id::text, ip) <> '' group by 1 having count(*) > 200) b
  left join juango_battle_players p on p.user_id::text = b.who;
  return jsonb_build_object('rows', rows, 'bursts', bursts);
end $$;
revoke all on function public.audit_alert_take() from public, anon, authenticated;
grant execute on function public.audit_alert_take() to service_role;

create extension if not exists pg_net;
select cron.unschedule('audit-alert') where exists (select 1 from cron.job where jobname = 'audit-alert');
select cron.schedule('audit-alert', '*/10 * * * *',
  $$select net.http_post('https://zqvxfundqjegjveifqus.supabase.co/functions/v1/audit-alert', '{}'::jsonb)$$);
