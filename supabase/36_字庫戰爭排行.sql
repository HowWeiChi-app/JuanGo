-- 字庫戰爭賽季排行榜（混入電腦）。在 07、35 之後於 SQL Editor 執行，可重跑。
-- 名次看本季通過的關數；同分先到的在前。關數由 App 回報（對局在手機上跑，伺服器沒法驗證）。
create table if not exists public.juango_wordwar_ranks (
  season     text not null,
  user_id    uuid not null references auth.users on delete cascade,
  passed     int  not null check (passed between 0 and 200),
  reached_at timestamptz not null default now(),
  primary key (season, user_id)
);
alter table public.juango_wordwar_ranks enable row level security;   -- 沒有 policy：只能透過下面的函式

-- 某一季的前 20 名和自己那一列。done＝這一季過了多少（電腦照它往上爬）；暱稱檢舉、封鎖沿用單字對戰那一套
create or replace function public.wordwar_season_rows(me uuid, s text, done float) returns jsonb
language sql security definer set search_path = public as $$
  with bots as (   -- 每季固定挑 40 個電腦名字；被檢舉過的不用
    select n as name, battle_bot_pid(n) as pid, false as mine,
           exists (select 1 from juango_battle_blocks b where b.blocker = me and b.bot_name = n) as blocked,
           floor(power((abs(hashtext(n || s || 'p')::bigint) % 1000) / 1000.0, 2) * 60 * (0.2 + 0.8 * done))::int
             + (abs(hashtext(n || s || 'b')::bigint) % 3)::int as passed,
           now() - make_interval(hours => (abs(hashtext(n || s || 't')::bigint) % 200)::int) as at
    from (select n from unnest(battle_bot_names()) n
          where not exists (select 1 from juango_battle_bot_removed x where x.name = n)
          order by hashtext(n || s) limit 40) x
  ), people as (
    select case when p.user_id is null then '玩家' || (abs(hashtext(r.user_id::text)::bigint) % 10000)
                else battle_board_name(r.user_id, me) end as name,
           p.pid::text as pid, r.user_id = me as mine, false as blocked, r.passed, r.reached_at as at
    from juango_wordwar_ranks r left join juango_battle_players p on p.user_id = r.user_id
    where r.season = s
  ), ranked as (
    select case when blocked then '匿名玩家' else name end as name, pid, mine, passed,
           row_number() over (order by passed desc, at) as rank
    from (select name, pid, mine, blocked, passed, at from bots where passed > 0
          union all select name, pid, mine, blocked, passed, at from people) a
  )
  select coalesce(jsonb_agg(jsonb_build_object('rank', rank, 'name', name, 'pid', pid, 'passed', passed, 'mine', mine) order by rank), '[]'::jsonb)
  from ranked where rank <= 20 or mine
$$;
revoke all on function public.wordwar_season_rows(uuid, text, float) from public, anon, authenticated;

-- 回報自己的進度，回傳本季即時排名和上季最終排名（上季沒有玩家上榜就是 null）
create or replace function public.wordwar_board(p_passed int) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  me   uuid := auth.uid();
  here timestamp := now() at time zone 'Asia/Taipei';
  y    int := extract(year from here)::int;
  part int := (extract(month from here)::int - 1) / 4;                 -- 四個月一季，和 App 一樣
  s    text := y || '-T' || (part + 1);
  prev text := case when part = 0 then (y - 1) || '-T3' else y || '-T' || part end;
  t0   timestamp := make_date(y, part * 4 + 1, 1);
begin
  if me is null then raise exception '請先登入'; end if;
  if p_passed > 0 then
    insert into juango_wordwar_ranks as r (season, user_id, passed) values (s, me, least(p_passed, 76))
      on conflict (season, user_id) do update set passed = excluded.passed, reached_at = now() where r.passed < excluded.passed;
  end if;
  return jsonb_build_object(
    'season', s,
    'rows', wordwar_season_rows(me, s, least(1, extract(epoch from here - t0) / extract(epoch from interval '120 days'))),
    'previous', prev,
    'last', case when exists (select 1 from juango_wordwar_ranks where season = prev)
                 then wordwar_season_rows(me, prev, 1) end);
end $$;

revoke all on function public.wordwar_board(int) from public, anon;
grant execute on function public.wordwar_board(int) to authenticated;
