-- 字庫戰爭進度同步：通關進度、單字圖鑑、進行中的局（節點進度）跟著帳號走。可重跑。
-- 合併規則（都在伺服器算，兩台同時上傳也不會互相蓋掉）：
--   通關進度：同一季取較大的；客戶端的季比較新就以客戶端為準，比較舊就忽略
--   圖鑑：每個單字的答對、答錯、星級各取較大，裝備取聯集
--   進行中的局：p_run_at（毫秒）比較新的才換掉；iOS 和安卓共用同一份格式（亂數狀態用有號 64 位元），讀不懂的一端會略過、照自己的局繼續
--   段位（通關進度）：同步時順便寫進本季排行；排行榜也改成讀這裡的進度，不再只信 App 回報
create table if not exists public.juango_wordwar_sync (
  user_id    uuid primary key references auth.users on delete cascade,
  season     text   not null default '',
  progress   int    not null default 0,
  dex        jsonb  not null default '{}'::jsonb,
  run        jsonb,
  run_at     bigint not null default 0,
  platform   text   not null default '',
  updated_at timestamptz not null default now()
);
alter table public.juango_wordwar_sync enable row level security;   -- 沒有 policy：只能透過下面的函式

-- 伺服器這一季的代號（台灣時間，四個月一季，和 App 一樣）
create or replace function public.wordwar_season_key() returns text language sql stable as $$
  select extract(year from (now() at time zone 'Asia/Taipei'))::int || '-T' || (((extract(month from (now() at time zone 'Asia/Taipei'))::int - 1) / 4) + 1)
$$;

create or replace function public.wordwar_sync(
  p_season text, p_progress int, p_dex jsonb, p_run jsonb, p_run_at bigint, p_platform text
) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  me  uuid := auth.uid();
  cur public.juango_wordwar_sync%rowtype;
  merged jsonb;
  k text; v jsonb; o jsonb;
begin
  if me is null then raise exception '請先登入'; end if;
  -- 壞資料或太大的不收
  if jsonb_typeof(coalesce(p_dex, '{}'::jsonb)) <> 'object' or length(coalesce(p_dex, '{}'::jsonb)::text) > 400000
     or length(coalesce(p_run, '{}'::jsonb)::text) > 200000 or p_progress < 0 or p_progress > 1000 then
    raise exception '資料格式不對';
  end if;
  insert into juango_wordwar_sync (user_id) values (me) on conflict do nothing;
  select * into cur from juango_wordwar_sync where user_id = me for update;

  if coalesce(p_season, '') > cur.season then
    cur.season := p_season; cur.progress := p_progress;
  elsif coalesce(p_season, '') = cur.season then
    cur.progress := greatest(cur.progress, p_progress);
  end if;

  merged := cur.dex;
  for k, v in select * from jsonb_each(coalesce(p_dex, '{}'::jsonb)) loop
    o := merged -> k;
    if o is null then
      merged := merged || jsonb_build_object(k, v);
    else
      merged := merged || jsonb_build_object(k, jsonb_build_object(
        'right', greatest(coalesce((o ->> 'right')::int, 0), coalesce((v ->> 'right')::int, 0)),
        'wrong', greatest(coalesce((o ->> 'wrong')::int, 0), coalesce((v ->> 'wrong')::int, 0)),
        'star',  greatest(coalesce((o ->> 'star')::int, 0),  coalesce((v ->> 'star')::int, 0)),
        'gear',  coalesce((select jsonb_agg(distinct g) from jsonb_array_elements(coalesce(o -> 'gear', '[]'::jsonb) || coalesce(v -> 'gear', '[]'::jsonb)) g), '[]'::jsonb)));
    end if;
  end loop;
  cur.dex := merged;

  if p_run_at > cur.run_at then
    cur.run := p_run; cur.run_at := p_run_at; cur.platform := coalesce(p_platform, '');
  end if;

  if cur.progress > 0 and cur.season = wordwar_season_key() then
    insert into juango_wordwar_ranks as r (season, user_id, passed) values (cur.season, me, least(cur.progress, 76))
      on conflict (season, user_id) do update set passed = excluded.passed, reached_at = now() where r.passed < excluded.passed;
  end if;
  update juango_wordwar_sync
     set season = cur.season, progress = cur.progress, dex = cur.dex, run = cur.run,
         run_at = cur.run_at, platform = cur.platform, updated_at = now()
   where user_id = me;
  return jsonb_build_object('season', cur.season, 'progress', cur.progress, 'dex', cur.dex,
                            'run', cur.run, 'run_at', cur.run_at, 'platform', cur.platform);
end $$;

revoke all on function public.wordwar_sync(text, int, jsonb, jsonb, bigint, text) from public, anon;
grant execute on function public.wordwar_sync(text, int, jsonb, jsonb, bigint, text) to authenticated;

-- 排行榜：本季的進度優先看同步表（伺服器存的），p_passed 只給還沒更新的舊版 App 用
create or replace function public.wordwar_board(p_passed int) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  me   uuid := auth.uid();
  here timestamp := now() at time zone 'Asia/Taipei';
  y    int := extract(year from here)::int;
  part int := (extract(month from here)::int - 1) / 4;
  s    text := y || '-T' || (part + 1);
  prev text := case when part = 0 then (y - 1) || '-T3' else y || '-T' || part end;
  t0   timestamp := make_date(y, part * 4 + 1, 1);
  mine int;
begin
  if me is null then raise exception '請先登入'; end if;
  select progress into mine from juango_wordwar_sync where user_id = me and season = s;
  mine := coalesce(mine, 0);
  if mine = 0 then mine := p_passed; end if;   -- 舊版 App：同步表還沒有就用回報的
  if mine > 0 then
    insert into juango_wordwar_ranks as r (season, user_id, passed) values (s, me, least(mine, 76))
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
