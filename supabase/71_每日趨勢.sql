-- 後台「每日趨勢」：API 花費、使用者的 AI 次數、對戰、新增使用者、AI 快取、資料庫大小。要在 50、57、69 之後，可以重跑。
-- 其他幾項從原本的資料表就算得出來；資料庫大小沒有歷史，從跑這個檔案那天起，每小時記一次，一天留最後一個數字。
create table if not exists 管理.db_daily (
  day    date   primary key,   -- 台灣日期
  bytes  bigint not null
);
revoke all on 管理.db_daily from public, anon, authenticated, service_role;

create or replace function public.db_size_note() returns void
language sql security definer set search_path = public as $$
  insert into 管理.db_daily (day, bytes) values ((now() at time zone 'Asia/Taipei')::date, pg_database_size(current_database()))
  on conflict (day) do update set bytes = excluded.bytes
$$;
select public.db_size_note();
select cron.schedule('db-size', '55 * * * *', 'select public.db_size_note()');

-- 每一項都是最近 p_days 天、一天一筆；沒有紀錄的日子：次數是 0，資料庫大小不列（不是 0）。
-- ai.since、size 的第一天是開始記錄的日子，更早的不是沒有用，是沒有記
create or replace function public.admin_trends(p_days int default 30) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_days int := least(greatest(coalesce(p_days, 30), 7), 90);
  v_today date := (now() at time zone 'Asia/Taipei')::date;
  v_from date := v_today - v_days + 1;
  v_at timestamptz := (v_today - v_days + 1)::timestamp at time zone 'Asia/Taipei';
begin
  return jsonb_build_object(
    'days', v_days,
    'cost', (select jsonb_agg(jsonb_build_object('day', d::date, 'n', coalesce(l.micros, 0), 'calls', coalesce(l.calls, 0)) order by d)
      from generate_series(v_from, v_today, interval '1 day') d
      left join (select day, sum(micros) as micros, sum(calls) as calls from 管理.ai_ledger where day >= v_from group by day) l on l.day = d::date),
    'cost_since', (select min(day) from 管理.ai_ledger),
    'calls', (select jsonb_agg(jsonb_build_object('day', d::date, 'n', coalesce(u.n, 0)) order by d)
      from generate_series(v_from, v_today, interval '1 day') d
      left join (select month, sum(calls) as n from juango_ai_usage where length(month) = 10 group by month) u on u.month = to_char(d, 'YYYY-MM-DD')),
    'calls_since', (select min(month) from juango_ai_usage where length(month) = 10),
    'battles', (select jsonb_agg(jsonb_build_object('day', d::date, 'n', coalesce(m.n, 0)) order by d)
      from generate_series(v_from, v_today, interval '1 day') d
      left join (select (created_at at time zone 'Asia/Taipei')::date as day, count(*) as n from juango_battle_matches where created_at >= v_at group by 1) m on m.day = d::date),
    'users', (select jsonb_agg(jsonb_build_object('day', d::date, 'n', coalesce(u.n, 0)) order by d)
      from generate_series(v_from, v_today, interval '1 day') d
      left join (select (created_at at time zone 'Asia/Taipei')::date as day, count(*) as n from auth.users where created_at >= v_at group by 1) u on u.day = d::date),
    'cache', (select jsonb_agg(jsonb_build_object('day', d::date, 'n', coalesce(c.n, 0)) order by d)
      from generate_series(v_from, v_today, interval '1 day') d
      left join (select (created_at at time zone 'Asia/Taipei')::date as day, count(*) as n from juango_ai_cache where created_at >= v_at group by 1) c on c.day = d::date),
    'size', coalesce((select jsonb_agg(jsonb_build_object('day', day, 'n', bytes) order by day) from 管理.db_daily where day >= v_from), '[]'::jsonb),
    -- 現在最占空間的表（含索引）
    'tables', coalesce((select jsonb_agg(jsonb_build_object('table', x.t, 'n', x.b) order by x.b desc) from (
      select c.relname::text as t, pg_total_relation_size(c.oid) as b from pg_class c
      where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' order by 2 desc limit 10) x), '[]'::jsonb));
end $$;

do $$ declare f text; begin
  foreach f in array array['db_size_note()', 'admin_trends(int)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
  end loop;
  grant execute on function public.admin_trends(int) to service_role;
end $$;
