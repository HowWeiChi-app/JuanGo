-- 每日快照：凌晨 4 點（台灣）把重要的表複製一份到私有 schema「快照」，留 7 天。整個檔可以重跑。
-- 要在 14_異動紀錄.sql 之後（沒跑成功的通知走 audit-alert）。
-- 擋的是亂刪亂改、SQL 打錯、App bug；Supabase 帳號被盜要靠另一份異地備份（私人倉庫 JuanGo-backup）。
--
-- 怎麼用（SQL Editor）：
--   看有哪幾天：        select * from 快照.清單 order by 日期 desc;
--   只補回不見的列：    select 快照.還原('2026-12-20', 'juango_user_backups');
--   改回那天的樣子：    select 快照.還原('2026-12-20', 'juango_user_backups', '覆蓋');
--   連多出來的也刪掉：  select 快照.還原('2026-12-20', 'entitlements', '完全一樣');
--   先試不留下結果：    begin; select 快照.還原(...); -- 看完 rollback;
-- 還原時觸發器和外鍵檢查是關的（不會連鎖刪除、不會寄可疑通知），所以有關聯的表要自己先還原上層
-- （課文：juango_books → juango_lessons → juango_pages；群組：juango_groups → 成員、清單、單字；
--   徽章：juango_badge_events → juango_badge_awards）。
-- auth.users、auth.identities 只存著備查，這個函式不還原它們。

create schema if not exists 快照;
revoke all on schema 快照 from public, anon, authenticated, service_role;

create table if not exists 快照.資料 (
  taken_on date  not null,
  tbl      text  not null,   -- schema.table
  data     jsonb not null    -- 一列
);
create index if not exists 資料_day_tbl on 快照.資料 (taken_on, tbl);

create table if not exists 快照.紀錄 (
  taken_on date        not null,
  tbl      text        not null,
  n        bigint      not null,
  at       timestamptz not null default now(),
  primary key (taken_on, tbl)
);

create or replace view 快照.清單 as
select taken_on as "日期", count(*) as "幾張表", sum(n) as "幾列", min(at) as "時間"
from 快照.紀錄 group by taken_on;

create or replace function 快照.拍() returns text
language plpgsql set search_path = pg_catalog as $$
declare
  d     date := (now() at time zone 'Asia/Taipei')::date;
  t     text;
  c     bigint;
  total bigint := 0;
begin
  -- 一天只拍一次：同一天重跑不能把早上好的那份換成被破壞後的
  if exists (select 1 from 快照.紀錄 where taken_on = d) then return d || ' 已經拍過'; end if;
  foreach t in array array[
    'auth.users', 'auth.identities',
    'public.entitlements', 'public.user_subscriptions', 'public.juango_store_events',
    'public.juango_user_backups', 'public.juango_books', 'public.juango_lessons', 'public.juango_pages',
    'public.juango_user_senses', 'public.juango_shared_lists', 'public.juango_word_reports',
    'public.juango_ai_usage', 'public.juango_quota_over', 'public.juango_dev_testers',
    'public.juango_wordwar_sync', 'public.juango_wordwar_ranks',
    'public.juango_battle_players', 'public.juango_battle_ratings', 'public.juango_battle_friends',
    'public.juango_battle_badges', 'public.juango_battle_blocks', 'public.juango_battle_unlimited',
    'public.juango_battle_matches', 'public.juango_battle_rules', 'public.juango_battle_banned_words',
    'public.juango_battle_locked_names', 'public.juango_battle_bot_removed',
    'public.juango_senses', 'public.juango_phrases', 'public.juango_phrase_forms', 'public.juango_phrase_components',
    'public.juango_testflight', 'public.juango_whats_new', 'public.juango_app_releases', 'public.juango_content_patch',
    'public.promo_campaigns', 'public.promo_codes', 'public.promo_claims',
    'public.beta_applicants', 'public.beta_tokens',
    'public.juango_badge_events', 'public.juango_badge_awards', 'public.juango_announcements',
    'public.juango_groups', 'public.juango_group_members', 'public.juango_group_lists', 'public.juango_group_words',
    'public.juango_book_submissions', 'public.juango_book_review_days',
    'public.juango_dev_reports', 'public.juango_nickname_reports', 'public.contact_messages',
    'public.juango_battle_season_themes', 'public.juango_battle_exam_dates',
    'public.deleted_accounts']
  loop
    if to_regclass(t) is null then continue; end if;
    execute format('insert into 快照.資料 select $1, $2, to_jsonb(x) from %s x', t::regclass) using d, t;
    get diagnostics c = row_count;
    insert into 快照.紀錄 (taken_on, tbl, n) values (d, t, c);
    total := total + c;
  end loop;
  delete from 快照.資料 where taken_on < d - 6;
  delete from 快照.紀錄 where taken_on < d - 6;
  return d || ' 拍了 ' || total || ' 列';
end $$;

create or replace function 快照.還原(p_day date, p_table text, p_mode text default '補回') returns text
language plpgsql set search_path = pg_catalog as $$
declare
  full_name text := 'public.' || p_table;
  rel       regclass := to_regclass(full_name);
  saved     bigint;
  cols      text;
  pk        text;
  pk_match  text;
  sets      text;
  conflict  text;
  put       bigint := 0;
  gone      bigint := 0;
  srr       text := current_setting('session_replication_role');
begin
  if p_mode not in ('補回', '覆蓋', '完全一樣') then raise exception '模式要是 補回、覆蓋 或 完全一樣'; end if;
  if rel is null then raise exception '沒有 % 這張表', full_name; end if;
  select n into saved from 快照.紀錄 where taken_on = p_day and tbl = full_name;
  if saved is null then raise exception '% 沒有 % 的快照', p_day, p_table; end if;

  select string_agg(quote_ident(a.attname), ', ' order by a.attnum) into pk
  from pg_index i join pg_attribute a on a.attrelid = i.indrelid and a.attnum = any(i.indkey)
  where i.indrelid = rel and i.indisprimary;
  if pk is null then raise exception '% 沒有主鍵，不能自動還原', p_table; end if;

  if saved = 0 then
    if p_mode = '完全一樣' then raise exception '那天這張表是空的，拒絕用「完全一樣」清空整張表'; end if;
    return p_table || '：那天是空的，沒有東西要還原';
  end if;

  -- 只用「現在還在、不是 generated、而且快照裡有」的欄位，之後新加的欄位不會被洗成 null
  select string_agg(quote_ident(a.attname), ', ' order by a.attnum),
         string_agg(format('%1$I = excluded.%1$I', a.attname), ', ' order by a.attnum)
           filter (where not exists (select 1 from pg_index i where i.indrelid = rel and i.indisprimary and a.attnum = any(i.indkey)))
    into cols, sets
  from pg_attribute a
  where a.attrelid = rel and a.attnum > 0 and not a.attisdropped and a.attgenerated = ''
    and (select s.data ? a.attname from 快照.資料 s where s.taken_on = p_day and s.tbl = full_name limit 1);

  conflict := case when p_mode = '補回' or sets is null then 'do nothing' else 'do update set ' || sets end;

  execute 'set local session_replication_role = replica';
  execute format(
    'insert into %1$s (%2$s) overriding system value
     select %2$s from (select (jsonb_populate_record(null::%1$s, s.data)).* from 快照.資料 s where s.taken_on = $1 and s.tbl = $2) r
     on conflict (%3$s) %4$s', rel, cols, pk, conflict) using p_day, full_name;
  get diagnostics put = row_count;

  if p_mode = '完全一樣' then
    select string_agg(format('r.%1$s = t.%1$s', k), ' and ') into pk_match from unnest(string_to_array(pk, ', ')) k;
    execute format(
      'delete from %1$s t where not exists (
         select 1 from (select (jsonb_populate_record(null::%1$s, s.data)).* from 快照.資料 s where s.taken_on = $1 and s.tbl = $2) r
         where %2$s)', rel, pk_match) using p_day, full_name;
    get diagnostics gone = row_count;
  end if;
  execute format('set local session_replication_role = %I', srr);

  return format('%s：寫回 %s 列，刪掉 %s 列（%s）', p_table, put, gone, p_mode);
end $$;

-- 今天沒拍成功就記一筆，audit-alert 會寄信（14_異動紀錄.sql 的 audit_reason 認得 tbl = '快照'）
create or replace function 快照.檢查() returns void
language plpgsql set search_path = pg_catalog as $$
begin
  if not exists (select 1 from 快照.紀錄 where taken_on = (now() at time zone 'Asia/Taipei')::date) then
    insert into 管理.audit_log (tbl, op, role, db_user) values ('快照', 'INSERT', 'postgres', 'postgres');
  end if;
end $$;

revoke all on all tables in schema 快照 from public, anon, authenticated, service_role;
revoke execute on all functions in schema 快照 from public, anon, authenticated, service_role;

-- 異地備份用的唯讀帳號：只讀得到快照這兩張表。密碼由 JuanGo-backup 的 setup.sh 設定，不寫在這裡。
do $$ begin
  if not exists (select 1 from pg_roles where rolname = 'backup_reader') then create role backup_reader login; end if;
end $$;
grant usage on schema 快照 to backup_reader;
grant select on 快照.資料, 快照.紀錄 to backup_reader;

select cron.unschedule(jobname) from cron.job where jobname in ('snapshot', 'snapshot-check');
select cron.schedule('snapshot', '0 20 * * *', $$select 快照.拍()$$);          -- 台灣 04:00
select cron.schedule('snapshot-check', '30 21 * * *', $$select 快照.檢查()$$);  -- 台灣 05:30
