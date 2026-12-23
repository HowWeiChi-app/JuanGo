-- 後台（捲字 Adm）的成員帳號。只有 Edge Function（functions/_shared/admin-auth.ts、beta-admin/accounts.ts）會叫。要在 20 之後，可以重跑。
-- 管理員是帳號 admin，密碼是 BETA_ADMIN_KEY，不在這張表。成員能做什麼看 perms，每個權限對到哪些動作寫在 functions/_shared/admin-auth.ts 的 PERMS。
-- 放在 schema「管理」：不經過 API，後台的「資料」頁也看不到。密碼只存 PBKDF2 的結果，登入代碼只存 SHA-256。
create table if not exists 管理.adm_accounts (
  username      text primary key check (username ~ '^[a-z0-9][a-z0-9._-]{2,19}$' and username <> 'admin'),
  salt          text not null,
  hash          text not null,
  must_change   boolean not null default true,   -- 還在用管理員給的初始密碼
  disabled_at   timestamptz,
  created_at    timestamptz not null default now(),
  last_login_at timestamptz
);
-- 新成員預設的權限；之後在後台「成員帳號」逐項開關
alter table 管理.adm_accounts add column if not exists perms text[] not null default '{reports,books,names,apply,grant,invite}';
create table if not exists 管理.adm_sessions (
  token_hash text primary key,
  username   text not null references 管理.adm_accounts on delete cascade,
  expires_at timestamptz not null default now() + interval '30 days'
);
create table if not exists 管理.adm_actions (
  id       bigint generated always as identity primary key,
  at       timestamptz not null default now(),
  username text not null,
  action   text not null,
  target   text not null default ''
);
revoke all on 管理.adm_accounts, 管理.adm_sessions, 管理.adm_actions from public, anon, authenticated, service_role;

create or replace function public.adm_account(p_username text) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('salt', salt, 'hash', hash, 'must_change', must_change) from 管理.adm_accounts where username = p_username and disabled_at is null
$$;

-- 登入成功：記下登入代碼。p_hash 要還是剛才比對的那一個，免得密碼同時被重設
create or replace function public.adm_login(p_username text, p_hash text, p_token text) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  delete from 管理.adm_sessions where expires_at < now();
  update 管理.adm_accounts set last_login_at = now() where username = p_username and hash = p_hash and disabled_at is null;
  if not found then return false; end if;
  insert into 管理.adm_sessions (token_hash, username) values (p_token, p_username);
  return true;
end $$;

create or replace function public.adm_session(p_token text) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('username', a.username, 'must_change', a.must_change, 'perms', a.perms) from 管理.adm_sessions s join 管理.adm_accounts a using (username)
  where s.token_hash = p_token and s.expires_at > now() and a.disabled_at is null
$$;

create or replace function public.adm_logout(p_token text) returns void
language sql security definer set search_path = public as $$ delete from 管理.adm_sessions where token_hash = p_token $$;

-- 新增帳號或重設密碼（重設會登出所有裝置）。回 ok／exists／gone
create or replace function public.adm_account_set(p_username text, p_salt text, p_hash text, p_new boolean) returns text
language plpgsql security definer set search_path = public as $$
begin
  if p_new then
    insert into 管理.adm_accounts (username, salt, hash) values (p_username, p_salt, p_hash) on conflict do nothing;
    return case when found then 'ok' else 'exists' end;
  end if;
  update 管理.adm_accounts set salt = p_salt, hash = p_hash, must_change = true where username = p_username;
  if not found then return 'gone'; end if;
  delete from 管理.adm_sessions where username = p_username;
  return 'ok';
end $$;

-- 本人改密碼：其他裝置登出，這一台留著
create or replace function public.adm_password(p_username text, p_old text, p_salt text, p_hash text, p_token text) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  update 管理.adm_accounts set salt = p_salt, hash = p_hash, must_change = false where username = p_username and hash = p_old and disabled_at is null;
  if not found then return false; end if;
  delete from 管理.adm_sessions where username = p_username and token_hash <> p_token;
  return true;
end $$;

create or replace function public.adm_account_disable(p_username text, p_disabled boolean) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  update 管理.adm_accounts set disabled_at = case when p_disabled then coalesce(disabled_at, now()) end where username = p_username;
  if not found then return false; end if;
  if p_disabled then delete from 管理.adm_sessions where username = p_username; end if;
  return true;
end $$;

create or replace function public.adm_account_perms(p_username text, p_perms text[]) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  update 管理.adm_accounts set perms = p_perms where username = p_username;
  return found;
end $$;

create or replace function public.adm_account_logout(p_username text) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  delete from 管理.adm_sessions where username = p_username;
  return exists (select 1 from 管理.adm_accounts where username = p_username);
end $$;

-- 刪除帳號，登入代碼一起刪；操作紀錄留著
create or replace function public.adm_account_delete(p_username text) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  delete from 管理.adm_accounts where username = p_username;
  return found;
end $$;

create or replace function public.adm_accounts() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'accounts', (select coalesce(jsonb_agg(jsonb_build_object('username', username, 'disabled', disabled_at is not null, 'must_change', must_change, 'perms', perms,
                   'devices', (select count(*) from 管理.adm_sessions s where s.username = a.username and s.expires_at > now()),
                   'created_at', created_at, 'last_login_at', last_login_at) order by disabled_at is not null, username), '[]') from 管理.adm_accounts a),
    'log', (select coalesce(jsonb_agg(to_jsonb(x) order by x.id desc), '[]') from (select * from 管理.adm_actions order by id desc limit 100) x))
$$;

-- 操作紀錄留一年
create or replace function public.adm_log(p_username text, p_action text, p_target text) returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from 管理.adm_actions where at < now() - interval '1 year';
  insert into 管理.adm_actions (username, action, target) values (p_username, p_action, left(coalesce(p_target, ''), 100));
end $$;

do $$ declare f text; begin
  foreach f in array array['adm_account(text)', 'adm_login(text,text,text)', 'adm_session(text)', 'adm_logout(text)', 'adm_account_set(text,text,text,boolean)',
    'adm_password(text,text,text,text,text)', 'adm_account_disable(text,boolean)', 'adm_account_perms(text,text[])',
    'adm_account_logout(text)', 'adm_account_delete(text)', 'adm_accounts()', 'adm_log(text,text,text)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to service_role', f);
  end loop;
end $$;
