-- 測試版下載頁（官網 /download/）和申請者後台（/beta-admin/），搭配 functions/beta-*。
-- 在 07_排位賽.sql 之後執行（寫 entitlements），可重跑。支援捲字（juango）和零記（lingo）。
-- 只有 Edge Function（service role）讀寫：表開 RLS 不開 policy，函式只授權給 service_role。
-- 安裝檔放私人 bucket beta-builds，路徑填進 secrets BETA_IPA_PATH、BETA_APK_PATH。

-- 申請者：同一個 App 同一個 Email 一筆，再填一次會更新
create table if not exists public.beta_applicants (
  id             uuid primary key default gen_random_uuid(),
  app            text not null default 'juango' check (app in ('juango', 'lingo')),
  email          text not null check (char_length(email) <= 254 and email = lower(email)),
  source         text not null check (source in ('instagram','threads','facebook','tiktok','youtube','x','dcard','xiaohongshu','friend','school','search','other')),
  nickname       text not null check (char_length(nickname) between 1 and 20),
  os             text not null check (os in ('ios','android')),
  ip_hash        text,
  signups        int not null default 1,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  pro_granted_at timestamptz,
  pro_user_id    uuid references auth.users on delete set null
);
create unique index if not exists beta_applicants_app_email on public.beta_applicants (app, email);
-- Android 封測：開發者在 Play Console 加入名單後，後台寄出邀請信的時間（只寄一次）
alter table public.beta_applicants add column if not exists play_invited_at timestamptz;
-- 後台忽略（重複、測試或垃圾申請）：不算進待辦，也不能寄信或開 Pro
alter table public.beta_applicants add column if not exists ignored_at timestamptz;

-- 一次性下載連結：只存 sha256，有效期內只能用一次
create table if not exists public.beta_tokens (
  token_hash   text primary key,
  applicant_id uuid not null references public.beta_applicants on delete cascade,
  os           text not null check (os in ('ios','android')),
  created_at   timestamptz not null default now(),
  expires_at   timestamptz not null,
  used_at      timestamptz
);
create index if not exists beta_tokens_created on public.beta_tokens (created_at);

-- 同一個 IP 的次數上限
create table if not exists public.beta_hits (
  ip_hash text not null,
  kind    text not null,
  at      timestamptz not null default now()
);
create index if not exists beta_hits_ip on public.beta_hits (ip_hash, kind, at);

alter table public.beta_applicants enable row level security;
alter table public.beta_tokens enable row level security;
alter table public.beta_hits enable row level security;
revoke all on public.beta_applicants, public.beta_tokens, public.beta_hits from anon, authenticated;

insert into storage.buckets (id, name, public, file_size_limit)
values ('beta-builds', 'beta-builds', false, 52428800)
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit;

-- 記一次，回傳這一小時內有沒有超過上限
create or replace function public.beta_rate_hit(p_ip_hash text, p_kind text, p_limit int) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  delete from beta_hits where at < now() - interval '1 day';
  if (select count(*) from beta_hits where ip_hash = p_ip_hash and kind = p_kind and at > now() - interval '1 hour') >= p_limit then
    return false;
  end if;
  insert into beta_hits (ip_hash, kind) values (p_ip_hash, p_kind);
  return true;
end $$;

-- 存申請並加一個下載 token。第一次回 'new'，再填回 'ok'
drop function if exists public.beta_signup(text, text, text, text, text, text, int);
create or replace function public.beta_signup(p_email text, p_source text, p_nickname text, p_os text,
  p_token_hash text, p_ip_hash text, p_minutes int default 30, p_app text default 'juango') returns text
language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_new boolean;
begin
  delete from beta_tokens where created_at < now() - interval '1 day';
  insert into beta_applicants (app, email, source, nickname, os, ip_hash)
  values (p_app, lower(p_email), p_source, p_nickname, p_os, p_ip_hash)
  on conflict (app, email) do update set source = excluded.source, nickname = excluded.nickname, os = excluded.os,
    ip_hash = excluded.ip_hash, updated_at = now(), signups = beta_applicants.signups + 1
  returning id, (xmax = 0) into v_id, v_new;
  insert into beta_tokens (token_hash, applicant_id, os, expires_at)
  values (p_token_hash, v_id, p_os, now() + make_interval(mins => least(greatest(p_minutes, 1), 60)));
  return case when v_new then 'new' else 'ok' end;
end $$;

-- 用掉 token：只有第一次回 ok（update … where used_at is null 是原子的）
create or replace function public.beta_use_token(p_token_hash text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare t beta_tokens; v_app text;
begin
  update beta_tokens set used_at = now()
   where token_hash = p_token_hash and used_at is null and expires_at > now() returning * into t;
  if found then
    select app into v_app from beta_applicants where id = t.applicant_id;
    return jsonb_build_object('status', 'ok', 'os', t.os, 'app', v_app);
  end if;
  select * into t from beta_tokens where token_hash = p_token_hash;
  if not found then return jsonb_build_object('status', 'invalid'); end if;
  select app into v_app from beta_applicants where id = t.applicant_id;
  return jsonb_build_object('status', case when t.used_at is not null then 'used' else 'expired' end, 'app', v_app);
end $$;

-- 簽下載網址失敗時還原，讓使用者可以再點一次
create or replace function public.beta_unuse_token(p_token_hash text) returns void
language sql security definer set search_path = public as $$
  update beta_tokens set used_at = null where token_hash = p_token_hash and expires_at > now()
$$;

create or replace function public.beta_list() returns jsonb
language sql stable security definer set search_path = public, auth as $$
  -- account：none 沒有帳號、unverified 要過驗證碼但沒登入成功、active 登入過、pro 登入過而且已經有 Pro
  select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'app', a.app, 'email', a.email, 'nickname', a.nickname, 'os', a.os,
    'source', a.source, 'created_at', a.created_at, 'pro_granted_at', a.pro_granted_at, 'play_invited_at', a.play_invited_at, 'ignored_at', a.ignored_at,
    'account', case when u.id is null then 'none' when has_pro(u.id) then 'pro' when u.last_sign_in_at is null then 'unverified' else 'active' end) order by a.created_at desc), '[]'::jsonb)
  from beta_applicants a left join lateral (select x.id, x.last_sign_in_at from auth.users x where lower(x.email) = a.email order by x.created_at limit 1) u on true
$$;

-- 一筆申請和它的帳號（auth.users 裡同一個 Email；沒登入過是 null）
create or replace function public.beta_grant_lookup(p_id uuid) returns jsonb
language sql stable security definer set search_path = public, auth as $$
  select jsonb_build_object('id', a.id, 'app', a.app, 'email', a.email, 'nickname', a.nickname, 'os', a.os,
    'source', a.source, 'created_at', a.created_at, 'pro_granted_at', a.pro_granted_at, 'play_invited_at', a.play_invited_at, 'ignored_at', a.ignored_at,
    'user_id', (select u.id from auth.users u where lower(u.email) = a.email order by u.created_at limit 1))
  from beta_applicants a where a.id = p_id
$$;

-- 開捲字 Pro（只接受捲字的申請）；已有更久的 Pro 不縮短
create or replace function public.beta_mark_granted(p_id uuid, p_user uuid, p_expires timestamptz) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from beta_applicants where id = p_id and app = 'juango') then return null; end if;
  insert into entitlements (user_id, entitlement, source, product_id, status, expires_at)
  values (p_user, 'juango_pro', 'promo', 'beta_tester', 'active', p_expires)
  on conflict (user_id, entitlement) do update set expires_at = excluded.expires_at, status = 'active', updated_at = now()
   where entitlements.expires_at < excluded.expires_at or entitlements.status not in ('active', 'grace');
  update beta_applicants set pro_granted_at = coalesce(pro_granted_at, now()), pro_user_id = p_user, updated_at = now() where id = p_id;
  return (select jsonb_build_object('id', id, 'app', app, 'email', email, 'nickname', nickname, 'os', os,
    'source', source, 'created_at', created_at, 'pro_granted_at', pro_granted_at, 'play_invited_at', play_invited_at) from beta_applicants where id = p_id);
end $$;

-- 標記 Android 封測邀請信已寄（只接受 Android 的捲字申請；已寄過就維持第一次的時間，回傳 null 表示不符合）
create or replace function public.beta_mark_invited(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  update beta_applicants set play_invited_at = coalesce(play_invited_at, now()), updated_at = now()
   where id = p_id and app = 'juango' and os = 'android';
  if not found then return null; end if;
  return (select jsonb_build_object('id', id, 'app', app, 'email', email, 'nickname', nickname, 'os', os,
    'source', source, 'created_at', created_at, 'pro_granted_at', pro_granted_at, 'play_invited_at', play_invited_at) from beta_applicants where id = p_id);
end $$;

-- 忽略或取消忽略（p_ignored = false 就清掉）
create or replace function public.beta_set_ignored(p_id uuid, p_ignored boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  update beta_applicants set ignored_at = case when p_ignored then coalesce(ignored_at, now()) else null end, updated_at = now()
   where id = p_id;
  if not found then return null; end if;
  return (select jsonb_build_object('id', id, 'app', app, 'email', email, 'nickname', nickname, 'os', os,
    'source', source, 'created_at', created_at, 'pro_granted_at', pro_granted_at, 'play_invited_at', play_invited_at, 'ignored_at', ignored_at) from beta_applicants where id = p_id);
end $$;

-- 同步 Pro：申請者的 Email 對到的捲字帳號，如果 entitlements 裡已經有有效的 juango_pro，就補上 pro_granted_at（不覆蓋既有時間）。回傳補了幾筆
create or replace function public.beta_sync_pro() returns int
language plpgsql security definer set search_path = public, auth as $$
declare n int;
begin
  update beta_applicants a set pro_granted_at = coalesce(a.pro_granted_at, now()), pro_user_id = coalesce(a.pro_user_id, u.id), updated_at = now()
    from auth.users u
   where lower(u.email) = a.email and a.app = 'juango' and a.pro_granted_at is null
     and exists (select 1 from entitlements e where e.user_id = u.id and e.entitlement = 'juango_pro'
                   and e.status in ('active', 'grace') and e.expires_at > now());
  get diagnostics n = row_count;
  return n;
end $$;

revoke all on function public.beta_rate_hit(text, text, int), public.beta_signup(text, text, text, text, text, text, int, text),
  public.beta_use_token(text), public.beta_unuse_token(text), public.beta_list(), public.beta_grant_lookup(uuid),
  public.beta_mark_granted(uuid, uuid, timestamptz), public.beta_mark_invited(uuid),
  public.beta_set_ignored(uuid, boolean), public.beta_sync_pro() from public, anon, authenticated;
grant execute on function public.beta_rate_hit(text, text, int), public.beta_signup(text, text, text, text, text, text, int, text),
  public.beta_use_token(text), public.beta_unuse_token(text), public.beta_list(), public.beta_grant_lookup(uuid),
  public.beta_mark_granted(uuid, uuid, timestamptz), public.beta_mark_invited(uuid),
  public.beta_set_ignored(uuid, boolean), public.beta_sync_pro() to service_role;
