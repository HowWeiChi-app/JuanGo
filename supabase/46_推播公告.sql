-- 推播公告：在這裡新增一列，時間到就推到大家的手機（iPhone 走 Apple 推播，Android 走 Firebase）。
-- 搭配 functions/push-announce。要在 18_開發帳號.sql（juango_dev_testers）之後，可以重跑。
--
-- 平常用後台的「公告」分頁發（58_後台公告.sql）。不經後台的話（用 SQL Editor，或在 Table Editor 打開 juango_announcements 新增一列）：
--   1. 先發給開發帳號自己看（audience 不寫就是 dev，不會推給別人）：
--        insert into public.juango_announcements (title, body) values ('標題', '內容');
--   2. 手機上看過沒問題，再改成所有人，一分鐘內送出，送出後無法收回：
--        update public.juango_announcements set audience = 'all' where id = 1;
--   可選：url（點通知後可以打開的網頁）、platform（all／ios／android）、publish_at（預約時間，要寫時區，例如 '2027-01-01 09:00+08'）。
-- 結果看 管理.推播公告。送出中的公告不要改標題和內容。

create table if not exists public.juango_announcements (
  id            bigint generated always as identity primary key,
  title         text not null check (char_length(title) between 1 and 60),
  body          text not null check (char_length(body) between 1 and 500),
  url           text check (url like 'https://%'),
  platform      text not null default 'all' check (platform in ('all', 'ios', 'android')),
  audience      text not null default 'dev' check (audience in ('dev', 'all')),
  publish_at    timestamptz not null default now(),
  created_at    timestamptz not null default now(),
  -- 以下由系統填
  sent_audience text,               -- 已經送完的對象；和 audience 不同就是還沒送
  sent_at       timestamptz,
  sent          integer not null default 0,
  failed        integer not null default 0,
  error         text,
  claimed_at    timestamptz,
  cursor_id     bigint not null default 0,   -- 送到哪一支手機；中途斷掉從這裡接著送，不會重複
  cursor_for    text
);
alter table public.juango_announcements enable row level security;
revoke all on public.juango_announcements from anon, authenticated;
-- 只發給這些版本，例如 {'ios 1.1.0 (14)'}；空的是全部。發給開發帳號時不管版本
alter table public.juango_announcements add column if not exists versions text[];
-- 只發給這一個人（排位賽暫停通知，62_排位管理.sql）；空的照 audience 和版本發
alter table public.juango_announcements add column if not exists target_user uuid references auth.users (id) on delete cascade;
comment on table public.juango_announcements is '推播公告：新增一列就會推送，audience 預設 dev（只給開發帳號）';

create table if not exists public.juango_push_tokens (
  id         bigint generated always as identity primary key,
  token      text not null unique,
  platform   text not null check (platform in ('ios', 'android')),
  bundle     text not null check (bundle in ('me.howweichi.juango', 'me.howweichi.juango.dev')),
  sandbox    boolean not null default false,   -- iOS 開發版走 Apple 的測試環境
  user_id    uuid references auth.users (id) on delete cascade,   -- 刪帳號時一起刪（26 會自動處理），App 會再用沒登入的身分登記
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.juango_push_tokens add column if not exists version text;   -- App 版本，例如 1.1.0 (14)；登記時回報
create index if not exists juango_push_tokens_created on public.juango_push_tokens (created_at);
alter table public.juango_push_tokens enable row level security;
revoke all on public.juango_push_tokens from anon, authenticated;
comment on table public.juango_push_tokens is '願意收公告通知的手機（推播用的裝置代碼），關掉通知就刪除';

-- App：登記這支手機。沒登入也可以；登入後再叫一次就會記下帳號，登出後則清掉
drop function if exists public.juango_push_register(text, text, text, boolean);   -- 多了版本；留著舊的，不帶版本的呼叫會分不出要用哪個
create or replace function public.juango_push_register(p_token text, p_platform text, p_bundle text, p_sandbox boolean default false, p_version text default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_platform = 'ios' and p_token !~ '^[0-9a-f]{64,200}$' then raise exception '裝置代碼格式不正確'; end if;
  if p_platform = 'android' and (p_token !~ '^[A-Za-z0-9_:-]+$' or length(p_token) not between 60 and 1000) then raise exception '裝置代碼格式不正確'; end if;
  -- 沒登入也能登記，所以擋一下灌假資料的
  if not exists (select 1 from juango_push_tokens where token = p_token)
     and (select count(*) from juango_push_tokens where created_at > now() - interval '1 hour') >= 2000 then
    raise exception '目前登記的裝置過多，請稍後再試';
  end if;
  insert into juango_push_tokens as t (token, platform, bundle, sandbox, user_id, version)
  values (p_token, p_platform, p_bundle, coalesce(p_sandbox, false), auth.uid(),
          case when p_version ~ '^[0-9]{1,4}(\.[0-9]{1,4}){0,3} \([0-9]{1,8}\)$' then p_version end)
  on conflict (token) do update
    set platform = excluded.platform, bundle = excluded.bundle, sandbox = excluded.sandbox,
        user_id = excluded.user_id, version = excluded.version, updated_at = now();
end $$;
revoke all on function public.juango_push_register(text, text, text, boolean, text) from public;
grant execute on function public.juango_push_register(text, text, text, boolean, text) to anon, authenticated;

-- App：關掉公告通知
create or replace function public.juango_push_unregister(p_token text) returns void
language sql security definer set search_path = public as $$
  delete from juango_push_tokens where token = p_token
$$;
revoke all on function public.juango_push_unregister(text) from public;
grant execute on function public.juango_push_unregister(text) to anon, authenticated;

-- 以下只給 Edge Function ------------------------------------------------------

-- 有沒有該送的（排程先看這個，沒有就不呼叫 Edge Function）
create or replace function public.juango_announce_due() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from juango_announcements
                  where publish_at <= now() and sent_audience is distinct from audience
                    and sent_audience is distinct from 'all'
                    and (claimed_at is null or claimed_at < now() - interval '3 minutes'))
$$;

-- 取一則來送。同時有兩個在跑也不會取到同一則；跑到一半斷掉，3 分鐘後會有人接手
create or replace function public.juango_announce_take()
returns table (id bigint, title text, body text, url text, audience text, after_id bigint)
language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
begin
  return query
    with one as (
      select a.id from juango_announcements a
       where a.publish_at <= now() and a.sent_audience is distinct from a.audience
         and a.sent_audience is distinct from 'all'
         and (a.claimed_at is null or a.claimed_at < now() - interval '3 minutes')
       order by a.publish_at limit 1 for update skip locked
    )
    update juango_announcements a
       set claimed_at = now(), error = null,
           -- 換了對象就從頭送、重新計數；同一個對象是接著送
           cursor_id = case when a.cursor_for = a.audience then a.cursor_id else 0 end,
           sent      = case when a.cursor_for = a.audience then a.sent else 0 end,
           failed    = case when a.cursor_for = a.audience then a.failed else 0 end,
           cursor_for = a.audience
      from one where a.id = one.id
    returning a.id, a.title, a.body, a.url, a.audience, a.cursor_id;
end $$;

-- 這一則接下來要送的手機。p_audience 是取件當下的對象：送到一半有人改了，這一輪仍照原本的送
create or replace function public.juango_announce_tokens(p_id bigint, p_audience text, p_after bigint, p_limit int default 200)
returns table (id bigint, token text, platform text, bundle text, sandbox boolean)
language sql stable security definer set search_path = public as $$
  select t.id, t.token, t.platform, t.bundle, t.sandbox
    from juango_push_tokens t join juango_announcements a on a.id = p_id
   where t.id > p_after
     and a.platform in ('all', t.platform)
     and (a.target_user is null or t.user_id = a.target_user)
     and (p_audience = 'dev' or a.versions is null or t.platform || ' ' || coalesce(t.version, '?') = any (a.versions))
     and (p_audience = 'all' or exists (select 1 from juango_dev_testers d where d.user_id = t.user_id))
   order by t.id limit p_limit
$$;

-- 送完一批：記下進度，刪掉已經移除 App 的手機
create or replace function public.juango_announce_progress(p_id bigint, p_after bigint, p_sent int, p_failed int, p_dead bigint[], p_pause boolean default false)
returns void language plpgsql security definer set search_path = public as $$
begin
  delete from juango_push_tokens where id = any (p_dead);
  update juango_announcements
     set cursor_id = p_after, sent = sent + p_sent, failed = failed + p_failed,
         claimed_at = case when p_pause then null else now() end   -- 時間到先收工：放掉，下一分鐘接著送
   where id = p_id;
end $$;

-- 全部送完，或記下為什麼送不出去（3 分鐘後會再試）
create or replace function public.juango_announce_done(p_id bigint, p_audience text, p_error text default null)
returns void language sql security definer set search_path = public as $$
  update juango_announcements
     set sent_audience = case when p_error is null then p_audience else sent_audience end,
         sent_at = case when p_error is null then now() else sent_at end,
         claimed_at = case when p_error is null then null else now() end,
         error = p_error
   where id = p_id
$$;

revoke all on function public.juango_announce_due() from public, anon, authenticated;
revoke all on function public.juango_announce_take() from public, anon, authenticated;
revoke all on function public.juango_announce_tokens(bigint, text, bigint, int) from public, anon, authenticated;
revoke all on function public.juango_announce_progress(bigint, bigint, int, int, bigint[], boolean) from public, anon, authenticated;
revoke all on function public.juango_announce_done(bigint, text, text) from public, anon, authenticated;
grant execute on function public.juango_announce_due() to service_role;
grant execute on function public.juango_announce_take() to service_role;
grant execute on function public.juango_announce_tokens(bigint, text, bigint, int) to service_role;
grant execute on function public.juango_announce_progress(bigint, bigint, int, int, bigint[], boolean) to service_role;
grant execute on function public.juango_announce_done(bigint, text, text) to service_role;

create schema if not exists 管理;
create or replace view 管理.推播公告 as
select id as 編號, title as 標題, body as 內容, url as 連結, platform as 平台,
       case when target_user is not null then '指定的人' when audience = 'all' then '所有人' else '開發帳號' end as 對象,
       publish_at as 預定時間,
       case when error is not null then '失敗，稍後重試'
            when sent_audience = audience then '已送出'
            when claimed_at is not null then '送出中'
            when publish_at > now() then '預約中' else '等待送出' end as 狀態,
       sent_at as 送出時間, sent as 成功, failed as 失敗, error as 錯誤
  from public.juango_announcements order by id desc;
revoke all on 管理.推播公告 from anon, authenticated;

-- 每分鐘看一次，有該送的才呼叫 Edge Function（部署時加 --no-verify-jwt）
create extension if not exists pg_cron;
create extension if not exists pg_net;
select cron.unschedule('push-announce') where exists (select 1 from cron.job where jobname = 'push-announce');
select cron.schedule('push-announce', '* * * * *',
  $$select net.http_post('https://zqvxfundqjegjveifqus.supabase.co/functions/v1/push-announce', '{}'::jsonb)
     where public.juango_announce_due()$$);
-- 半年沒打開 App 的手機不再推
select cron.unschedule('push-token-cleanup') where exists (select 1 from cron.job where jobname = 'push-token-cleanup');
select cron.schedule('push-token-cleanup', '17 19 * * *',
  $$delete from public.juango_push_tokens where updated_at < now() - interval '180 days'$$);
