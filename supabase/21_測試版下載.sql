-- 捲字測試版下載頁（官網 /download/juango/）和申請者後台（/beta-admin/），搭配 functions/beta-signup、beta-download、beta-admin。
-- 在 07_排位賽.sql 之後執行（會寫 public.entitlements）；可以重複執行。Supabase → SQL Editor。
-- 跑過 22_校板測試版下載.sql 之後如果重跑這個檔，要接著重跑 22。
-- 只有 Edge Function（service role）讀寫這些表：表都開 RLS 但不開 policy，函式都只授權給 service_role。
-- 安裝檔放私人 bucket beta-builds（Dashboard › Storage 上傳），路徑填進 secrets BETA_IPA_PATH、BETA_APK_PATH。

-- 申請者：同一個 Email 一筆，再填一次會更新來源、暱稱、手機
create table if not exists public.beta_applicants (
  id             uuid primary key default gen_random_uuid(),
  email          text not null unique check (char_length(email) <= 254 and email = lower(email)),
  source         text not null check (source in ('instagram','threads','facebook','tiktok','youtube','x','dcard','xiaohongshu','friend','school','search','other')),
  nickname       text not null check (char_length(nickname) between 1 and 20),
  os             text not null check (os in ('ios','android')),
  ip_hash        text,                                  -- 最後一次送出的 IP（加鹽雜湊，不存原本的 IP）
  signups        int  not null default 1,               -- 填了幾次（拿新的下載連結也算）
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  pro_granted_at timestamptz,                           -- 後台按「一鍵啟用 Pro」的時間
  pro_user_id    uuid references auth.users on delete set null
);
alter table public.beta_applicants enable row level security;

-- 一次性下載連結：只存 token 的 sha256，30 分鐘內有效、只能用一次。一天以前的會被清掉
create table if not exists public.beta_tokens (
  token_hash   text primary key,
  applicant_id uuid not null references public.beta_applicants on delete cascade,
  os           text not null check (os in ('ios','android')),
  created_at   timestamptz not null default now(),
  expires_at   timestamptz not null,
  used_at      timestamptz
);
create index if not exists beta_tokens_created on public.beta_tokens (created_at);
alter table public.beta_tokens enable row level security;

-- 同一個 IP 的次數上限
create table if not exists public.beta_hits (
  ip_hash text not null,
  kind    text not null,                                -- 'signup'、'admin'
  at      timestamptz not null default now()
);
create index if not exists beta_hits_ip on public.beta_hits (ip_hash, kind, at);
alter table public.beta_hits enable row level security;

revoke all on public.beta_applicants, public.beta_tokens, public.beta_hits from anon, authenticated;

-- 安裝檔：私人 bucket，不開 policy，只有 service role 能簽下載網址。50MB 是 Supabase 免費方案單檔上限
insert into storage.buckets (id, name, public, file_size_limit)
values ('beta-builds', 'beta-builds', false, 52428800)
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit;

-- ---------------------------------------------------------------- 給 Edge Function 呼叫的函式

-- 記一次並回傳這一小時內還沒超過上限。順便清掉一天以前的紀錄。
create or replace function public.beta_rate_hit(p_ip_hash text, p_kind text, p_limit int) returns boolean
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  delete from beta_hits where at < now() - interval '1 day';
  select count(*) into n from beta_hits where ip_hash = p_ip_hash and kind = p_kind and at > now() - interval '1 hour';
  if n >= p_limit then return false; end if;
  insert into beta_hits (ip_hash, kind) values (p_ip_hash, p_kind);
  return true;
end $$;

-- 存（或更新）申請，加一個新的下載 token。第一次申請回傳 'new'（beta-signup 會寄信通知開發者），同 Email 再填回傳 'ok'
create or replace function public.beta_signup(p_email text, p_source text, p_nickname text, p_os text,
                                              p_token_hash text, p_ip_hash text, p_minutes int default 30) returns text
language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_new boolean;
begin
  delete from beta_tokens where created_at < now() - interval '1 day';
  insert into beta_applicants (email, source, nickname, os, ip_hash)
  values (lower(p_email), p_source, p_nickname, p_os, p_ip_hash)
  on conflict (email) do update set source = excluded.source, nickname = excluded.nickname, os = excluded.os,
    ip_hash = excluded.ip_hash, updated_at = now(), signups = beta_applicants.signups + 1
  returning id, (xmax = 0) into v_id, v_new;   -- xmax = 0：這一列是新插入的，不是更新
  insert into beta_tokens (token_hash, applicant_id, os, expires_at)
  values (p_token_hash, v_id, p_os, now() + make_interval(mins => least(greatest(p_minutes, 1), 60)));
  return case when v_new then 'new' else 'ok' end;
end $$;

-- 用掉 token：同一個 token 只有第一次會拿到 ok（update … where used_at is null 是原子的，同時打兩次也只有一次成功）
create or replace function public.beta_use_token(p_token_hash text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare t beta_tokens;
begin
  update beta_tokens set used_at = now()
   where token_hash = p_token_hash and used_at is null and expires_at > now()
  returning * into t;
  if found then return jsonb_build_object('status', 'ok', 'os', t.os); end if;
  select * into t from beta_tokens where token_hash = p_token_hash;
  if not found then return jsonb_build_object('status', 'invalid'); end if;
  if t.used_at is not null then return jsonb_build_object('status', 'used'); end if;
  return jsonb_build_object('status', 'expired');
end $$;

-- 簽下載網址失敗時還原，讓使用者可以再點一次
create or replace function public.beta_unuse_token(p_token_hash text) returns void
language sql security definer set search_path = public as $$
  update beta_tokens set used_at = null where token_hash = p_token_hash and expires_at > now()
$$;

-- 後台列表，新的在前
create or replace function public.beta_list() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'email', email, 'nickname', nickname, 'os', os, 'source', source,
                                               'created_at', created_at, 'pro_granted_at', pro_granted_at)
                            order by created_at desc), '[]'::jsonb)
  from beta_applicants
$$;

-- 一筆申請和它的捲字帳號（auth.users 裡同一個 Email；沒登入過是 null）
create or replace function public.beta_grant_lookup(p_id uuid) returns jsonb
language sql stable security definer set search_path = public, auth as $$
  select jsonb_build_object('id', a.id, 'email', a.email, 'nickname', a.nickname, 'os', a.os, 'source', a.source,
                            'created_at', a.created_at, 'pro_granted_at', a.pro_granted_at,
                            'user_id', (select u.id from auth.users u where lower(u.email) = a.email order by u.created_at limit 1))
  from beta_applicants a where a.id = p_id
$$;

-- RevenueCat 開好之後：寫進 entitlements（App 現在看這張表）、標記已開。已經有更久的 Pro 就不縮短。回傳那一列
create or replace function public.beta_mark_granted(p_id uuid, p_user uuid, p_expires timestamptz) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  insert into entitlements (user_id, entitlement, source, product_id, status, expires_at)
  values (p_user, 'juango_pro', 'promo', 'beta_tester', 'active', p_expires)
  on conflict (user_id, entitlement) do update set expires_at = excluded.expires_at, status = 'active', updated_at = now()
   where entitlements.expires_at < excluded.expires_at or entitlements.status not in ('active', 'grace');
  update beta_applicants set pro_granted_at = coalesce(pro_granted_at, now()), pro_user_id = p_user, updated_at = now() where id = p_id;
  return (select jsonb_build_object('id', id, 'email', email, 'nickname', nickname, 'os', os, 'source', source,
                                    'created_at', created_at, 'pro_granted_at', pro_granted_at)
          from beta_applicants where id = p_id);
end $$;

revoke all on function public.beta_rate_hit(text, text, int), public.beta_signup(text, text, text, text, text, text, int),
  public.beta_use_token(text), public.beta_unuse_token(text), public.beta_list(), public.beta_grant_lookup(uuid),
  public.beta_mark_granted(uuid, uuid, timestamptz)
  from public, anon, authenticated;
grant execute on function public.beta_rate_hit(text, text, int), public.beta_signup(text, text, text, text, text, text, int),
  public.beta_use_token(text), public.beta_unuse_token(text), public.beta_list(), public.beta_grant_lookup(uuid),
  public.beta_mark_granted(uuid, uuid, timestamptz)
  to service_role;
