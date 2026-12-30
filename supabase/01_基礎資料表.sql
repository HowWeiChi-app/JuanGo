-- 帳號備份、分享清單、單字回報，以及防灌滿的上限。新專案第一個跑，可重跑。

create table if not exists public.juango_user_backups (
  user_id    uuid primary key references auth.users on delete cascade default auth.uid(),
  data       jsonb not null check (pg_column_size(data) < 5000000),
  updated_at timestamptz not null default now()
);
alter table public.juango_user_backups enable row level security;
drop policy if exists "own backup" on public.juango_user_backups;
create policy "own backup" on public.juango_user_backups for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- 分享清單：知道 8 碼就能複製；只有主人能改。代碼 1 小時到 7 天過期（hours 欄，App 讓使用者選；舊版 App 沒送就是 72 小時），再分享一次重新計時。
create or replace function public.new_share_code() returns text
language sql volatile as $$
  select string_agg(substr('23456789ABCDEFGHJKMNPQRSTUVWXYZ', 1 + floor(random() * 31)::int, 1), '')
  from generate_series(1, 8)
$$;

create table if not exists public.juango_shared_lists (
  code       text primary key default public.new_share_code(),
  owner      uuid not null references auth.users on delete cascade default auth.uid(),
  name       text not null check (char_length(name) between 1 and 60),
  data       jsonb not null check (pg_column_size(data) < 1000000),
  word_count int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '72 hours'
);
alter table public.juango_shared_lists add column if not exists hours integer not null default 72;
alter table public.juango_shared_lists enable row level security;
drop policy if exists "owner manages" on public.juango_shared_lists;
create policy "owner manages" on public.juango_shared_lists for all to authenticated
  using (owner = auth.uid()) with check (owner = auth.uid());

create or replace function public.shared_list_expiry() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  -- 後台擋下的名稱（55_名稱掃描.sql）不能再分享
  if exists (select 1 from juango_battle_locked_names l where lower(l.name) = lower(trim(new.name))) then raise exception '這個名稱不能使用'; end if;
  new.hours := least(168, greatest(1, coalesce(new.hours, 72)));
  new.expires_at := now() + make_interval(hours => new.hours);
  new.updated_at := now();
  return new;
end $$;
drop trigger if exists shared_list_expiry on public.juango_shared_lists;
create trigger shared_list_expiry before insert or update on public.juango_shared_lists
  for each row execute function public.shared_list_expiry();

-- 每人同時最多 10 個沒過期的（更新同一代碼不算新增）
create or replace function public.shared_list_limit() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform pg_advisory_xact_lock(hashtext('juango_shared_lists:' || new.owner::text));
  if (select count(*) from juango_shared_lists where owner = new.owner and expires_at > now()) >= 10 then
    raise exception '分享清單最多 10 個，請先到「我的分享」刪掉不用的，或等舊的過期';
  end if;
  return new;
end $$;
revoke all on function public.shared_list_limit() from public, anon, authenticated;
drop trigger if exists shared_list_limit on public.juango_shared_lists;
create trigger shared_list_limit before insert on public.juango_shared_lists
  for each row execute function public.shared_list_limit();

-- 只能用代碼取，不能列出或搜尋
drop function if exists public.get_shared_list(text);
create function public.get_shared_list(p_code text)
returns table (code text, name text, data jsonb, word_count int, updated_at timestamptz, expires_at timestamptz)
language sql stable security definer set search_path = public as $$
  select s.code, s.name, s.data, s.word_count, s.updated_at, s.expires_at from juango_shared_lists s
   where s.code = upper(replace(trim(p_code), '-', '')) and s.expires_at > now()
$$;
revoke all on function public.get_shared_list(text) from public;
grant execute on function public.get_shared_list(text) to anon, authenticated;

create extension if not exists pg_cron;
select cron.unschedule('delete-expired-shared-lists') where exists (select 1 from cron.job where jobname = 'delete-expired-shared-lists');
select cron.schedule('delete-expired-shared-lists', '17 * * * *', 'delete from public.juango_shared_lists where expires_at <= now()');

-- 單字回報：不登入也能送，API 讀不回來。回 'ok'，或 'duplicate'／'limited'（App 都當作送出）。
-- 上限：每台裝置或帳號每天 30 則；沒登入的全部加起來每小時 200 則。
create table if not exists public.juango_word_reports (
  id          bigserial primary key,
  user_id     uuid references auth.users on delete set null,
  device      text check (char_length(device) <= 64),
  client_id   uuid unique,
  word        text check (char_length(word) <= 80),
  exam_ref    text check (char_length(exam_ref) <= 20),
  kind        text not null check (kind in ('meaning','ipa','pos','example','example_zh','audio','similar','level','exam','other')),
  note        text check (char_length(note) <= 200),
  snapshot    jsonb not null check (pg_column_size(snapshot) < 8000),
  app_version text check (char_length(app_version) <= 20),
  platform    text check (platform in ('ios','android')),
  status      text not null default 'pending' check (status in ('pending','fixed','wontfix')),
  created_at  timestamptz not null default now()
);
create index if not exists word_reports_status on public.juango_word_reports (status, created_at);
create index if not exists word_reports_device_day on public.juango_word_reports (device, created_at);
create index if not exists word_reports_user_day on public.juango_word_reports (user_id, created_at);
create index if not exists word_reports_created on public.juango_word_reports (created_at);
alter table public.juango_word_reports enable row level security;

create or replace function public.report_word(
  p_client_id uuid, p_word text, p_exam_ref text, p_kind text, p_note text, p_snapshot jsonb,
  p_app_version text, p_platform text, p_device text
) returns text
language plpgsql security definer set search_path = public as $$
declare
  who uuid := auth.uid();
  today timestamptz := date_trunc('day', now() at time zone 'Asia/Taipei') at time zone 'Asia/Taipei';
begin
  if p_word is null and p_exam_ref is null then raise exception '沒有要回報的單字或題目'; end if;
  if exists (select 1 from juango_word_reports where client_id = p_client_id) then return 'duplicate'; end if;
  if exists (
    select 1 from juango_word_reports r
     where r.kind = p_kind and r.word is not distinct from lower(p_word) and r.exam_ref is not distinct from p_exam_ref
       and r.created_at >= today
       and (case when who is not null then r.user_id = who else r.user_id is null and r.device = p_device end)
  ) then return 'duplicate'; end if;
  if (select count(*) from juango_word_reports r where r.created_at >= today
        and ((who is not null and r.user_id = who) or (p_device is not null and r.device = p_device))) >= 30
  then return 'limited'; end if;
  if who is null and (select count(*) from juango_word_reports r
                       where r.user_id is null and r.created_at >= now() - interval '1 hour') >= 200
  then return 'limited'; end if;
  insert into juango_word_reports (user_id, device, client_id, word, exam_ref, kind, note, snapshot, app_version, platform)
  values (who, p_device, p_client_id, lower(p_word), p_exam_ref, p_kind, nullif(trim(p_note), ''),
          coalesce(p_snapshot, '{}'::jsonb), p_app_version, p_platform);
  return 'ok';
end $$;
revoke all on function public.report_word(uuid, text, text, text, text, jsonb, text, text, text) from public;
grant execute on function public.report_word(uuid, text, text, text, text, jsonb, text, text, text) to anon, authenticated;
