-- 雲端 AI 的額度：Pro 每天 100 次、每週 500 次（台灣時間，每天 00:00、每週一 00:00 重置）。整個檔可以重跑。
-- 查一個字、寫一句例句都是 1 次，AI 錯因分析一次扣 5；共用快取有的不算，AI 沒回應就退回。
-- 先跑這個檔，再部署 functions/ai。12、42 的舊函式（ai_take、ai_refund）留著，換版期間舊的 function 還會用到。
-- 用量沿用 juango_ai_usage：month 欄放日期 'YYYY-MM-DD'（以前的每月紀錄是 'YYYY-MM'，長度不同，不會算在一起）。

-- 額度只寫在這裡：扣次數和 App 顯示用同一份
create or replace function public.ai_limits() returns table (day_limit int, week_limit int)
language sql immutable set search_path = public as $$ select 100, 500 $$;
revoke all on function public.ai_limits() from public, anon, authenticated;

create or replace function public.ai_used(p_user uuid) returns table (day_used int, week_used int)
language sql stable security definer set search_path = public as $$
  with t as (select (now() at time zone 'Asia/Taipei')::date as today)
  select coalesce(sum(u.calls) filter (where u.month = to_char(t.today, 'YYYY-MM-DD')), 0)::int,
         coalesce(sum(u.calls), 0)::int
  from t left join juango_ai_usage u on u.user_id = p_user and length(u.month) = 10
    and u.month >= to_char(date_trunc('week', t.today), 'YYYY-MM-DD') and u.month <= to_char(t.today, 'YYYY-MM-DD')
$$;
revoke all on function public.ai_used(uuid) from public, anon, authenticated;

-- 先扣再問 AI。回 'ok'、'not_pro'、'quota_day'、'quota_week'
create or replace function public.ai_use(p_user uuid, p_cost int) returns text
language plpgsql security definer set search_path = public as $$
declare u record; l record;
begin
  if p_cost is null or p_cost < 1 then raise exception 'p_cost must be positive'; end if;
  if not has_pro(p_user) then return 'not_pro'; end if;
  -- 同一個人的要求排隊算，同時送很多個也不會超過
  perform pg_advisory_xact_lock(hashtextextended('juango_ai:' || p_user, 0));
  select * into u from ai_used(p_user);
  select * into l from ai_limits();
  if u.week_used + p_cost > l.week_limit then return 'quota_week'; end if;
  if u.day_used + p_cost > l.day_limit then return 'quota_day'; end if;
  insert into juango_ai_usage (user_id, month, calls)
  values (p_user, to_char(now() at time zone 'Asia/Taipei', 'YYYY-MM-DD'), p_cost)
  on conflict (user_id, month) do update set calls = juango_ai_usage.calls + excluded.calls;
  return 'ok';
end $$;
revoke all on function public.ai_use(uuid, int) from public, anon, authenticated;
grant execute on function public.ai_use(uuid, int) to service_role;

-- 退回：退在最近扣的那一天（剛好跨過半夜時是昨天）
create or replace function public.ai_unuse(p_user uuid, p_cost int) returns void
language sql security definer set search_path = public as $$
  update juango_ai_usage set calls = greatest(0, calls - greatest(p_cost, 0))
  where user_id = p_user and month = (
    select max(month) from juango_ai_usage where user_id = p_user and length(month) = 10
      and month >= to_char((now() at time zone 'Asia/Taipei')::date - 1, 'YYYY-MM-DD'))
$$;
revoke all on function public.ai_unuse(uuid, int) from public, anon, authenticated;
grant execute on function public.ai_unuse(uuid, int) to service_role;

-- 設定頁的額度：自己的用量、上限和重置的時間（epoch 秒）
create or replace function public.ai_quota() returns jsonb
language sql stable security definer set search_path = public as $$
  select case when auth.uid() is not null then (
    select jsonb_build_object(
      'day', jsonb_build_object('used', u.day_used, 'limit', l.day_limit,
        'resets_at', extract(epoch from (t.today + 1)::timestamp at time zone 'Asia/Taipei')::bigint),
      'week', jsonb_build_object('used', u.week_used, 'limit', l.week_limit,
        'resets_at', extract(epoch from (date_trunc('week', t.today) + interval '7 days')::timestamp at time zone 'Asia/Taipei')::bigint))
    from ai_used(auth.uid()) u, ai_limits() l, (select (now() at time zone 'Asia/Taipei')::date as today) t)
  end
$$;
revoke all on function public.ai_quota() from public, anon;
grant execute on function public.ai_quota() to authenticated;
