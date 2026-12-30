-- 後台總覽的補充數字：真的有付費 Pro 的人數、近期使用人數。包在 juango_monitor_stats（57）外面。要在 12、29、47、57 之後，可以重跑。
-- 原本的 subscriptions_active 數的是購買筆數，贊助、重複買和過期的都算在內，後台不再顯示。
-- 有實際金額才算付費：測試購買（TestFlight、App 審核）、兌換碼、免費試用、沒記到金額的都另外給人數。分法和 Adm 的 Purchase.how 一樣，改了要一起改。
create or replace function public.admin_stats() returns jsonb
language sql stable security definer set search_path = public as $$
  with bought as (
    select *, case when sandbox then 'test' when kind = 'renewing' and price > 0 then 'paid' when offer_code is not null then 'code'
                   when price > 0 then 'paid' when price is null then 'unknown' when kind = 'renewing' then 'trial' else 'code' end as how from user_subscriptions
  ), renewing as (
    select distinct user_id, how from bought where kind = 'renewing' and status in ('active', 'grace', 'canceled') and expires_at > now()
  ), pass as (
    -- 每一包用到什麼時候照 12 算：會接在前一包、訂閱和送的 Pro 後面
    select distinct a.user_id, a.how from bought a cross join lateral juango_pro_passes(a.user_id) p
    where a.kind = 'prepaid' and p.id = a.id and p.ends_at > now()
  ), pro as (
    select user_id, how from renewing union select user_id, how from pass
  ), used as (
    select user_id, max(at) as at from (
      select user_id, seen_at as at from juango_online union all select user_id, updated_at from juango_user_backups
      union all select user_id, updated_at from juango_push_tokens) x where user_id is not null group by user_id
  )
  select juango_monitor_stats() || jsonb_build_object(
    'paid_people', (select count(*) from pro where how = 'paid'),
    'paid_renewing', (select count(*) from renewing where how = 'paid'), 'paid_pass', (select count(*) from pass where how = 'paid'),
    'code_people', (select count(*) from pro where how = 'code'), 'test_people', (select count(*) from pro where how = 'test'),
    'trial_people', (select count(*) from pro where how = 'trial'), 'unknown_people', (select count(*) from pro where how = 'unknown'),
    'active_7d', (select count(*) from used where at > now() - interval '7 days'),
    'active_30d', (select count(*) from used where at > now() - interval '30 days'))
$$;
revoke all on function public.admin_stats() from public, anon, authenticated;
grant execute on function public.admin_stats() to service_role;
