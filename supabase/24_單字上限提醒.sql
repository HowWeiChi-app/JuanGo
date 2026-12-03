-- 免費版超過 1000 個單字：30 天寬限期和三封 Email 提醒（官網服務條款「免費版的單字上限」）。
-- 在 12_訂閱.sql 之後執行，可以重複執行。排程用到 pg_cron 和 pg_net（14_異動紀錄.sql 已經開過）。
--
-- 單字數由 App 回報（quota_report）：備份裡省略了和內建字典一樣的程度，伺服器自己算不準。
-- 回報的數字只影響自己的提醒信；寬限期滿能不能新增單字是 App 決定的。
--
-- 提醒信由 Edge Function quota-warn 寄：開始超過當下、剩 7 天、剩 1 天。

create table if not exists public.juango_quota_over (
  user_id    uuid primary key references auth.users on delete cascade,
  over_since timestamptz not null,
  words      int not null,
  mailed     smallint not null default 0,    -- 已經寄到第幾封
  claimed_at timestamptz,                    -- 取走要寄的時間；寄失敗一小時後可以再取
  updated_at timestamptz not null default now()
);
-- 沒有任何 policy：只能透過下面的函式讀寫
alter table public.juango_quota_over enable row level security;
revoke all on public.juango_quota_over from anon, authenticated;

-- 這個帳號最後一次 Pro 到期的時間；沒訂過（或只有退款的）是 null
create or replace function public.quota_pro_ended(p_user uuid) returns timestamptz
language sql stable security definer set search_path = public as $$
  select max(t.x) from (
    select e.expires_at as x from entitlements e
     where e.user_id = p_user and e.entitlement in ('juango_pro', 'gos_pro')
    union all
    select s.expires_at from user_subscriptions s
     where s.user_id = p_user and s.kind = 'renewing' and s.status <> 'refunded'
       and (s.product_id like 'juango_pro_%' or s.product_id like 'gos_pro_%')
    union all
    select s.purchased_at + make_interval(days => s.days) from user_subscriptions s
     where s.user_id = p_user and s.kind = 'prepaid' and s.status <> 'refunded' and s.days > 0
  ) t where t.x <= now()
$$;
revoke all on function public.quota_pro_ended(uuid) from public, anon, authenticated;

-- App 打開、同步完之後呼叫。p_used 是佔名額的單字數（有 Pro 時傳 0）；
-- p_since 是這支裝置開始超過的時間（沒登入時就超過的話，從那時候起算，最多往回 30 天）。
-- 回傳 {over_since}：這個帳號開始超過的時間，Unix 秒數（換手機也一樣）；沒訂過 Pro、現在有 Pro、
-- 或從來沒超過是 null。
create or replace function public.quota_report(p_used int, p_since timestamptz default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  v_ended timestamptz;
  v_since timestamptz;
begin
  if me is null then raise exception '請先登入'; end if;
  if p_used is null then raise exception '缺少單字數'; end if;
  if has_pro(me) or has_pro(me, 'gos_pro') then
    delete from juango_quota_over where user_id = me;
    return jsonb_build_object('over_since', null);
  end if;
  if p_used <= 1000 then
    -- 回到上限內：不再寄信，但開始時間留著，刪掉再匯入不會重新算 30 天
    update juango_quota_over set words = greatest(p_used, 0), updated_at = now()
     where user_id = me returning over_since into v_since;
  else
    v_ended := quota_pro_ended(me);
    -- 寬限期只給 Pro 到期的帳號
    if v_ended is null then return jsonb_build_object('over_since', null); end if;
    -- 不早於這次到期的時間：別台手機留著上一次的舊日期也不會讓寬限期消失
    v_since := greatest(least(coalesce(p_since, now()), now()), now() - interval '30 days', v_ended);
    insert into juango_quota_over as q (user_id, over_since, words)
    values (me, v_since, least(p_used, 1000000))
    on conflict (user_id) do update
      set over_since = greatest(least(q.over_since, excluded.over_since), v_ended),
          words = excluded.words, updated_at = now()
    returning q.over_since into v_since;
  end if;
  return jsonb_build_object('over_since', floor(extract(epoch from v_since))::bigint);
end $$;
revoke all on function public.quota_report(int, timestamptz) from public, anon;
grant execute on function public.quota_report(int, timestamptz) to authenticated;

-- 取出現在該寄的提醒（只給 Edge Function）。已經訂閱的順便刪掉；寬限期過了或回到上限內就不寄。
create or replace function public.quota_mail_take(p_limit int default 50)
returns table (user_id uuid, email text, words int, over_since timestamptz, stage int)
language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
begin
  delete from juango_quota_over q where has_pro(q.user_id) or has_pro(q.user_id, 'gos_pro');
  return query
    with picked as (
      -- 條件都寫在鎖住的這一層，兩個同時執行也不會取到同一封
      select q.user_id, u.email::text as email, s.stage
        from juango_quota_over q
        join auth.users u on u.id = q.user_id
       cross join lateral (
         select case when now() >= q.over_since + interval '29 days' then 3
                     when now() >= q.over_since + interval '23 days' then 2
                     else 1 end as stage) s
       where u.email is not null
         and q.words > 1000
         and now() < q.over_since + interval '30 days'
         and s.stage > q.mailed
         and (q.claimed_at is null or q.claimed_at < now() - interval '1 hour')
       order by q.over_since
       limit p_limit
         for update of q skip locked
    )
    update juango_quota_over q set claimed_at = now()
      from picked p
     where q.user_id = p.user_id
    returning q.user_id, p.email, q.words, q.over_since, p.stage;
end $$;
revoke all on function public.quota_mail_take(int) from public, anon, authenticated;
grant execute on function public.quota_mail_take(int) to service_role;

-- 寄出成功後記下來
create or replace function public.quota_mail_done(p_user uuid, p_stage int) returns void
language sql security definer set search_path = public as $$
  update juango_quota_over set mailed = greatest(mailed, p_stage), claimed_at = null where user_id = p_user
$$;
revoke all on function public.quota_mail_done(uuid, int) from public, anon, authenticated;
grant execute on function public.quota_mail_done(uuid, int) to service_role;

-- 每小時呼叫一次 Edge Function（部署時加 --no-verify-jwt）
create extension if not exists pg_cron;
create extension if not exists pg_net;
select cron.unschedule('quota-warn') where exists (select 1 from cron.job where jobname = 'quota-warn');
select cron.schedule('quota-warn', '41 * * * *',
  $$select net.http_post('https://zqvxfundqjegjveifqus.supabase.co/functions/v1/quota-warn', '{}'::jsonb)$$);
