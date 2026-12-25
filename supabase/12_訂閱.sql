-- 訂閱（跨平台 Pro）和雲端 AI 配額。在 07_排位賽.sql、11_課文書架.sql 之後執行，可重跑。
-- 使用者不能寫 user_subscriptions；由伺服器（service role）寫入。
-- 商品：juango_pro_monthly/yearly、gos_pro_monthly/yearly（續訂，gos 也解鎖捲字）、
--       juango.pass_180（180 天衝刺包，天數疊加）、juango.tip.mars（只給徽章）。

create table if not exists public.user_subscriptions (
  id                      bigint generated always as identity primary key,
  user_id                 uuid not null references auth.users on delete cascade,
  product_id              text not null,
  platform                text not null check (platform in ('app_store', 'play_store', 'promo')),
  kind                    text not null check (kind in ('renewing', 'prepaid', 'tip')),
  original_transaction_id text not null,
  purchased_at            timestamptz not null default now(),
  expires_at              timestamptz,   -- 續訂型：商店給的；預付型：null（用 days 疊加）
  days                    int,
  status                  text not null default 'active' check (status in ('active', 'grace', 'canceled', 'expired', 'refunded')),
  updated_at              timestamptz not null default now(),
  unique (platform, original_transaction_id)
);
create index if not exists user_subscriptions_user on public.user_subscriptions (user_id);
alter table public.user_subscriptions enable row level security;
drop policy if exists "read own subscriptions" on public.user_subscriptions;
create policy "read own subscriptions" on public.user_subscriptions for select using (auth.uid() = user_id);
grant select on public.user_subscriptions to authenticated;

-- TestFlight、App 審核的測試購買（29 寫入；空的是不知道）
alter table public.user_subscriptions add column if not exists sandbox boolean;

-- 每個衝刺包用到什麼時候。依購買順序，從「目前到期日」和「購買時間」較晚者往後加；目前到期日包含訂閱和送的 Pro。
-- 測試購買不用付錢，可以一直買：每次只給 1 天、不累加，夠 App 審核看到解鎖，也刷不了 Pro。
-- 算到期日（這裡）、最後到期時間（24）、後台人數（70）都用這一份。
create or replace function public.juango_pro_passes(p_user uuid) returns table (id bigint, ends_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
declare v_end timestamptz; r record;
begin
  select max(x) into v_end from (
    -- expired 也算：已經過期的日期本身不給 Pro，但訂閱期間買的衝刺包要接在它後面，標成過期後不能縮短
    select s.expires_at x from user_subscriptions s
     where s.user_id = p_user and s.kind = 'renewing' and s.status in ('active', 'grace', 'canceled', 'expired')
       and (s.product_id like 'juango_pro_%' or s.product_id like 'gos_pro_%')
    union all
    -- 送的到期了還是 active；expired 是收回的，不算
    select e.expires_at from entitlements e
     where e.user_id = p_user and e.entitlement = 'juango_pro' and e.status in ('active', 'grace', 'canceled')) t;
  for r in select s.id, s.purchased_at, s.days, s.sandbox from user_subscriptions s
            where s.user_id = p_user and s.kind = 'prepaid' and s.status <> 'refunded' and s.days > 0
            order by s.purchased_at, s.id loop
    id := r.id;
    if r.sandbox then
      ends_at := r.purchased_at + interval '1 day';
    else
      v_end := greatest(v_end, r.purchased_at) + make_interval(days => r.days);
      ends_at := v_end;
    end if;
    return next;
  end loop;
end $$;

-- 捲字 Pro 到期時間（null = 沒有）：訂閱、送的、衝刺包取最晚
create or replace function public.juango_pro_expires_at(p_user uuid) returns timestamptz
language sql stable security definer set search_path = public as $$
  select case when max(x) > now() then max(x) end from (
    select s.expires_at x from user_subscriptions s
     where s.user_id = p_user and s.kind = 'renewing' and s.status in ('active', 'grace', 'canceled', 'expired')
       and (s.product_id like 'juango_pro_%' or s.product_id like 'gos_pro_%')
    union all
    select e.expires_at from entitlements e
     where e.user_id = p_user and e.entitlement = 'juango_pro' and e.status in ('active', 'grace', 'canceled')
    union all
    select p.ends_at from juango_pro_passes(p_user) p) t
$$;

create or replace function public.gos_pro_expires_at(p_user uuid) returns timestamptz
language sql stable security definer set search_path = public as $$
  select case when max(x) > now() then max(x) end from (
    select s.expires_at x from user_subscriptions s
     where s.user_id = p_user and s.kind = 'renewing' and s.product_id like 'gos_pro_%' and s.status in ('active', 'grace', 'canceled')
    union all
    select e.expires_at from entitlements e
     where e.user_id = p_user and e.entitlement = 'gos_pro' and e.status in ('active', 'grace', 'canceled')
  ) t
$$;

create or replace function public.has_pro(p_user uuid, p_app text default 'juango_pro') returns boolean
language sql stable security definer set search_path = public as $$
  select case p_app when 'gos_pro' then gos_pro_expires_at(p_user) is not null
                    else juango_pro_expires_at(p_user) is not null end
$$;

create or replace function public.my_subscription() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); v_gos timestamptz; v_juango timestamptz;
begin
  if me is null then return jsonb_build_object('plan', null); end if;
  v_gos := gos_pro_expires_at(me);
  v_juango := juango_pro_expires_at(me);
  return jsonb_build_object(
    'plan', case when v_gos is not null then 'gos' when v_juango is not null then 'juango' end,
    'expires_at', greatest(v_gos, v_juango),
    'renewing', exists (select 1 from user_subscriptions s where s.user_id = me and s.kind = 'renewing' and s.status in ('active', 'grace')),
    'supporter', exists (select 1 from user_subscriptions s where s.user_id = me and s.kind = 'tip' and s.status <> 'refunded'));
end $$;

revoke all on function public.juango_pro_passes(uuid), public.juango_pro_expires_at(uuid), public.gos_pro_expires_at(uuid) from public, anon, authenticated;
grant execute on function public.my_subscription() to authenticated;

-- 雲端 AI（functions/ai）：Pro 每月（台灣時間）最多 p_limit 次。回 'ok'、'not_pro'、'quota'
create table if not exists public.juango_ai_usage (
  user_id uuid not null references auth.users on delete cascade,
  month   text not null,
  calls   int not null default 0,
  primary key (user_id, month)
);
alter table public.juango_ai_usage enable row level security;
drop policy if exists "read own ai usage" on public.juango_ai_usage;
create policy "read own ai usage" on public.juango_ai_usage for select using (auth.uid() = user_id);
grant select on public.juango_ai_usage to authenticated;

create or replace function public.ai_take(p_user uuid, p_limit int) returns text
language plpgsql security definer set search_path = public as $$
declare v_calls int;
begin
  if not has_pro(p_user) then return 'not_pro'; end if;
  insert into juango_ai_usage (user_id, month, calls) values (p_user, to_char(now() at time zone 'Asia/Taipei', 'YYYY-MM'), 1)
  on conflict (user_id, month) do update set calls = juango_ai_usage.calls + 1 where juango_ai_usage.calls < p_limit
  returning calls into v_calls;
  return case when v_calls is null then 'quota' else 'ok' end;
end $$;
revoke all on function public.ai_take(uuid, int) from public, anon, authenticated;
