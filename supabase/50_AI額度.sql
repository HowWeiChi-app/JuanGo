-- 雲端 AI 的額度按花費算（台灣時間，每天 00:00、每週一 00:00 重置）。整個檔可以重跑。
-- 上限 = 次數上限（每天 100、每週 500）× 查一個字的花費 × 75%。單位是微美元（百萬分之一美元）。
-- 查字、例句、舊版 App 的錯因分析、自訂提示詞都照 API 的實際用量扣；共用快取有的不算，AI 沒回應就退回。
-- 新版的錯因分析（Sonnet）不算在這個額度裡：每週固定 2 次（檔案最後面的 ai_analysis_*）。
-- 還有剩就能再問一次（一次錯因分析可能比一天的上限還貴），問完照實際花費扣，超過就等重置。
-- 先跑這個檔，再部署 functions/ai。12、42 的舊函式（ai_take、ai_refund）和這裡的 ai_use、ai_unuse 留給換版期間的舊 function。
-- 用量沿用 juango_ai_usage：month 欄放日期 'YYYY-MM-DD'（以前的每月紀錄是 'YYYY-MM'，長度不同，不會算在一起）；
-- micros 是花費，calls 是問 AI 的次數（後台看的）。

alter table public.juango_ai_usage add column if not exists micros int not null default 0;

-- 查一個字大約花多少（Haiku 5.5）。改價或換模型時，這裡和 functions/ai/handler.ts 的 WORD_MICROS 一起改
create or replace function public.ai_word_micros() returns int
language sql immutable set search_path = public as $$ select 75 $$;
revoke all on function public.ai_word_micros() from public, anon, authenticated;

-- 額度只寫在這裡：扣款和 App 顯示用同一份
create or replace function public.ai_limits() returns table (day_limit int, week_limit int)
language plpgsql stable security definer set search_path = public as $$
begin
  -- 次數在後台「系統設定」改（68_後台設定.sql，要先跑），預設每天 100、每週 500
  return query select adm_setting('ai_day') * ai_word_micros() * 3 / 4, adm_setting('ai_week') * ai_word_micros() * 3 / 4;
end $$;
revoke all on function public.ai_limits() from public, anon, authenticated;

create or replace function public.ai_used(p_user uuid) returns table (day_used int, week_used int)
language sql stable security definer set search_path = public as $$
  with t as (select (now() at time zone 'Asia/Taipei')::date as today)
  select coalesce(sum(u.micros) filter (where u.month = to_char(t.today, 'YYYY-MM-DD')), 0)::int,
         coalesce(sum(u.micros), 0)::int
  from t left join juango_ai_usage u on u.user_id = p_user and length(u.month) = 10
    and u.month >= to_char(date_trunc('week', t.today), 'YYYY-MM-DD') and u.month <= to_char(t.today, 'YYYY-MM-DD')
$$;
revoke all on function public.ai_used(uuid) from public, anon, authenticated;

-- 先預扣再問 AI。成功回記帳的日期（結算要用），不行回 'not_pro'、'ai_off'、'quota_day'、'quota_week'
create or replace function public.ai_reserve(p_user uuid, p_micros int) returns text
language plpgsql security definer set search_path = public as $$
declare u record; l record; today text := to_char(now() at time zone 'Asia/Taipei', 'YYYY-MM-DD');
begin
  if p_micros is null or p_micros < 1 then raise exception 'p_micros must be positive'; end if;
  if not has_pro(p_user) then return 'not_pro'; end if;
  if adm_setting('ai_on') = 0 then return 'ai_off'; end if;   -- 後台關掉了（68）
  -- 同一個人的要求排隊算，同時送很多個也只會超過一次
  perform pg_advisory_xact_lock(hashtextextended('juango_ai:' || p_user, 0));
  select * into u from ai_used(p_user);
  select * into l from ai_limits();
  if u.week_used >= l.week_limit then return 'quota_week'; end if;
  if u.day_used >= l.day_limit then return 'quota_day'; end if;
  insert into juango_ai_usage (user_id, month, calls, micros) values (p_user, today, 1, p_micros)
  on conflict (user_id, month) do update
    set calls = juango_ai_usage.calls + 1, micros = juango_ai_usage.micros + excluded.micros;
  return today;
end $$;
revoke all on function public.ai_reserve(uuid, int) from public, anon, authenticated;
grant execute on function public.ai_reserve(uuid, int) to service_role;

-- 結算：把預扣的換成實際花費（0 = 全部退回，次數也不算）
create or replace function public.ai_settle(p_user uuid, p_day text, p_reserved int, p_actual int) returns void
language sql security definer set search_path = public as $$
  update juango_ai_usage
  set micros = greatest(0, micros - greatest(p_reserved, 0) + greatest(p_actual, 0)),
      calls = greatest(0, calls - case when p_actual <= 0 then 1 else 0 end)
  where user_id = p_user and month = p_day
$$;
revoke all on function public.ai_settle(uuid, text, int, int) from public, anon, authenticated;
grant execute on function public.ai_settle(uuid, text, int, int) to service_role;

-- 舊版 function 用的：一次算查一個字的花費
create or replace function public.ai_use(p_user uuid, p_cost int) returns text
language plpgsql security definer set search_path = public as $$
declare r text;
begin
  if p_cost is null or p_cost < 1 then raise exception 'p_cost must be positive'; end if;
  r := ai_reserve(p_user, p_cost * ai_word_micros());
  return case when r in ('not_pro', 'quota_day', 'quota_week') then r else 'ok' end;
end $$;
revoke all on function public.ai_use(uuid, int) from public, anon, authenticated;
grant execute on function public.ai_use(uuid, int) to service_role;

-- 退回：退在最近扣的那一天（剛好跨過半夜時是昨天）
create or replace function public.ai_unuse(p_user uuid, p_cost int) returns void
language sql security definer set search_path = public as $$
  update juango_ai_usage set micros = greatest(0, micros - greatest(p_cost, 0) * ai_word_micros())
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

-- ── 新版錯因分析（task "analysis"）：每人每週 2 次，不扣上面的花費額度 ──
-- 次數記在同一張表的 analyses 欄；和上面一樣週一 00:00（台灣時間）重算
alter table public.juango_ai_usage add column if not exists analyses int not null default 0;

create or replace function public.ai_analysis_limit() returns int
language sql immutable set search_path = public as $$ select 2 $$;
revoke all on function public.ai_analysis_limit() from public, anon, authenticated;

-- 先佔一次再問 AI。成功回記帳的日期（退回時要用），不行回 'not_pro'、'ai_off'、'quota_analysis'
create or replace function public.ai_analysis_reserve(p_user uuid) returns text
language plpgsql security definer set search_path = public as $$
declare t date := (now() at time zone 'Asia/Taipei')::date; today text := to_char(t, 'YYYY-MM-DD');
begin
  if not has_pro(p_user) then return 'not_pro'; end if;
  if adm_setting('ai_on') = 0 then return 'ai_off'; end if;   -- 後台關掉了（68）
  perform pg_advisory_xact_lock(hashtextextended('juango_ai:' || p_user, 0));   -- 同時送兩個也搶不到多的
  if (select coalesce(sum(analyses), 0) from juango_ai_usage
       where user_id = p_user and length(month) = 10
         and month >= to_char(date_trunc('week', t), 'YYYY-MM-DD') and month <= today) >= ai_analysis_limit() then
    return 'quota_analysis';
  end if;
  insert into juango_ai_usage (user_id, month, calls, analyses) values (p_user, today, 1, 1)
  on conflict (user_id, month) do update
    set calls = juango_ai_usage.calls + 1, analyses = juango_ai_usage.analyses + 1;
  return today;
end $$;
revoke all on function public.ai_analysis_reserve(uuid) from public, anon, authenticated;
grant execute on function public.ai_analysis_reserve(uuid) to service_role;

-- AI 沒回應或回答不能用：那一次退回
create or replace function public.ai_analysis_refund(p_user uuid, p_day text) returns void
language sql security definer set search_path = public as $$
  update juango_ai_usage set analyses = greatest(0, analyses - 1), calls = greatest(0, calls - 1)
  where user_id = p_user and month = p_day
$$;
revoke all on function public.ai_analysis_refund(uuid, text) from public, anon, authenticated;
grant execute on function public.ai_analysis_refund(uuid, text) to service_role;
