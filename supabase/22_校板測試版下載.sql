-- 測試版下載頁加上校板（官網 /download/bango/）。在 21_測試版下載.sql 之後執行；可以重複執行。Supabase → SQL Editor。
-- 要先跑這個檔，再部署新版的 beta-signup、beta-download、beta-admin。舊版函式在跑完這個檔之後照樣能用（沒帶 app 就是捲字）。
-- 重跑過 21 的話，要接著重跑這個檔（21 會把函式蓋回只有捲字的版本）。
begin;

-- 同一個 Email 可以各申請一次捲字和校板；舊資料都是捲字
alter table public.beta_applicants add column if not exists app text not null default 'juango';
alter table public.beta_applicants drop constraint if exists beta_applicants_app_check;
alter table public.beta_applicants add constraint beta_applicants_app_check check (app in ('juango', 'bango'));
alter table public.beta_applicants drop constraint if exists beta_applicants_email_key;
create unique index if not exists beta_applicants_app_email on public.beta_applicants (app, email);

-- 多一個 p_app 參數，舊的 7 個參數版本要先拿掉，不然沒帶 p_app 的呼叫會分不出要用哪一個
drop function if exists public.beta_signup(text, text, text, text, text, text, int);
create or replace function public.beta_signup(p_email text, p_source text, p_nickname text, p_os text,
                                              p_token_hash text, p_ip_hash text, p_minutes int default 30,
                                              p_app text default 'juango') returns text
language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_new boolean;
begin
  delete from beta_tokens where created_at < now() - interval '1 day';
  insert into beta_applicants (app, email, source, nickname, os, ip_hash)
  values (p_app, lower(p_email), p_source, p_nickname, p_os, p_ip_hash)
  on conflict (app, email) do update set source = excluded.source, nickname = excluded.nickname, os = excluded.os,
    ip_hash = excluded.ip_hash, updated_at = now(), signups = beta_applicants.signups + 1
  returning id, (xmax = 0) into v_id, v_new;   -- xmax = 0：這一列是新插入的，不是更新
  insert into beta_tokens (token_hash, applicant_id, os, expires_at)
  values (p_token_hash, v_id, p_os, now() + make_interval(mins => least(greatest(p_minutes, 1), 60)));
  return case when v_new then 'new' else 'ok' end;
end $$;

-- 回傳多帶 app，beta-download 用它決定給哪個安裝檔、出錯時轉回哪一頁
create or replace function public.beta_use_token(p_token_hash text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare t beta_tokens; v_app text;
begin
  update beta_tokens set used_at = now()
   where token_hash = p_token_hash and used_at is null and expires_at > now()
  returning * into t;
  if found then
    select app into v_app from beta_applicants where id = t.applicant_id;
    return jsonb_build_object('status', 'ok', 'os', t.os, 'app', v_app);
  end if;
  select * into t from beta_tokens where token_hash = p_token_hash;
  if not found then return jsonb_build_object('status', 'invalid'); end if;
  select app into v_app from beta_applicants where id = t.applicant_id;
  return jsonb_build_object('status', case when t.used_at is not null then 'used' else 'expired' end, 'app', v_app);
end $$;

create or replace function public.beta_list() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'app', app, 'email', email, 'nickname', nickname, 'os', os, 'source', source,
                                               'created_at', created_at, 'pro_granted_at', pro_granted_at)
                            order by created_at desc), '[]'::jsonb)
  from beta_applicants
$$;

create or replace function public.beta_grant_lookup(p_id uuid) returns jsonb
language sql stable security definer set search_path = public, auth as $$
  select jsonb_build_object('id', a.id, 'app', a.app, 'email', a.email, 'nickname', a.nickname, 'os', a.os, 'source', a.source,
                            'created_at', a.created_at, 'pro_granted_at', a.pro_granted_at,
                            'user_id', (select u.id from auth.users u where lower(u.email) = a.email order by u.created_at limit 1))
  from beta_applicants a where a.id = p_id
$$;

-- 開的是捲字 Pro，只接受捲字的申請
create or replace function public.beta_mark_granted(p_id uuid, p_user uuid, p_expires timestamptz) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from beta_applicants where id = p_id and app = 'juango') then return null; end if;
  insert into entitlements (user_id, entitlement, source, product_id, status, expires_at)
  values (p_user, 'juango_pro', 'promo', 'beta_tester', 'active', p_expires)
  on conflict (user_id, entitlement) do update set expires_at = excluded.expires_at, status = 'active', updated_at = now()
   where entitlements.expires_at < excluded.expires_at or entitlements.status not in ('active', 'grace');
  update beta_applicants set pro_granted_at = coalesce(pro_granted_at, now()), pro_user_id = p_user, updated_at = now() where id = p_id;
  return (select jsonb_build_object('id', id, 'app', app, 'email', email, 'nickname', nickname, 'os', os, 'source', source,
                                    'created_at', created_at, 'pro_granted_at', pro_granted_at)
          from beta_applicants where id = p_id);
end $$;

revoke all on function public.beta_signup(text, text, text, text, text, text, int, text) from public, anon, authenticated;
grant execute on function public.beta_signup(text, text, text, text, text, text, int, text) to service_role;

commit;
