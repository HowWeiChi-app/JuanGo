-- ⚠️ 已經在用的資料庫不要單獨重跑這個檔：它會把 battle_join、battle_quit 等換回最早的版本。
--    真的重跑了，要依序再跑：06_對戰題庫.sql → 07_排位賽.sql → 08_對戰社交.sql → 09_房間等候室.sql → 12_訂閱.sql → 16_對戰權限.sql。
-- JuanGo live battles: 5 rounds, same questions, faster right answers score more, the last round counts 1.5x.
-- Run once in Supabase → SQL Editor, then run 06_對戰題庫.sql.
--
-- The apps only call the battle_* functions granted at the end of this file. Every table has row-level security
-- and no policy, so answers, ratings and scores can't be read or changed directly.

create table if not exists public.juango_battle_players (
  user_id    uuid primary key references auth.users on delete cascade,
  name       text not null,
  rating     int  not null,
  games      int  not null default 0,
  wins       int  not null default 0,
  losses     int  not null default 0,
  draws      int  not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.juango_battle_words (
  term     text primary key,
  lv       smallint not null check (lv between 1 and 6),
  pos      text not null default '',
  zh       text not null,
  meanings text[] not null
);
create index if not exists battle_words_lv on public.juango_battle_words (lv);

create table if not exists public.juango_battle_matches (
  id          uuid primary key default gen_random_uuid(),
  code        text unique,                 -- friend matches only
  rated       boolean not null,
  status      text not null default 'waiting' check (status in ('waiting', 'playing', 'finished')),
  p1          uuid not null references auth.users on delete cascade,
  p2          uuid references auth.users on delete cascade,
  p1_seen     timestamptz not null default now(),
  p2_seen     timestamptz not null default now(),
  round       smallint not null default 0,
  p1_score    int not null default 0,
  p2_score    int not null default 0,
  winner      uuid,
  reason      text,                        -- score | left | abandoned
  p1_delta    int not null default 0,
  p2_delta    int not null default 0,
  created_at  timestamptz not null default now(),
  finished_at timestamptz
);
create index if not exists battle_matches_p1 on public.juango_battle_matches (p1, status);
create index if not exists battle_matches_p2 on public.juango_battle_matches (p2, status);

create table if not exists public.juango_battle_rounds (
  match_id  uuid not null references public.juango_battle_matches on delete cascade,
  n         smallint not null check (n between 1 and 5),
  term      text not null,
  zh        text not null,
  to_zh     boolean not null,              -- true: English prompt, Chinese options
  prompt    text not null,
  options   text[] not null,
  answer    smallint not null,
  starts_at timestamptz,
  ends_at   timestamptz,
  closed_at timestamptz,
  p1_pick   smallint, p1_ms int, p1_points int not null default 0,
  p2_pick   smallint, p2_ms int, p2_points int not null default 0,
  primary key (match_id, n)
);

-- Computer opponents: a match with no p2 is played against the rating and name stored here,
-- and each round holds the answer the computer will give and when.
alter table public.juango_battle_matches add column if not exists bot_name text;
alter table public.juango_battle_matches add column if not exists bot_rating int;
alter table public.juango_battle_rounds add column if not exists bot_pick smallint;
alter table public.juango_battle_rounds add column if not exists bot_ms int;

create table if not exists public.juango_battle_queue (
  user_id   uuid primary key references auth.users on delete cascade,
  rating    int not null,
  joined_at timestamptz not null default now(),
  last_seen timestamptz not null default now(),
  match_id  uuid references public.juango_battle_matches on delete cascade
);

alter table public.juango_battle_players enable row level security;
alter table public.juango_battle_words   enable row level security;
alter table public.juango_battle_matches enable row level security;
alter table public.juango_battle_rounds  enable row level security;
alter table public.juango_battle_queue   enable row level security;

-- ------------------------------------------------------------------ rules

-- Six ranks, one per word level, 200 points each: 400 is 第 3 級 (高一), 1000 and up is 第 6 級.


-- Stands in for the computer wherever a winner's id is needed.
create or replace function public.battle_bot_id() returns uuid
language sql immutable set search_path = public as $$
  select '00000000-0000-0000-0000-000000000000'::uuid
$$;

-- A right answer is worth 100 at once, falling to 50 at the 10-second limit; round 5 counts 1.5x.
create or replace function public.battle_points(n int, ms int) returns int
language sql immutable set search_path = public as $$
  -- 100 points falling to 30 along a curve, steepest at the start, so quick answers rarely tie
  select round((30 + 70 * power(1 - least(greatest(ms, 0), 10000) / 10000.0, 2)) * (case when n = 5 then 1.5 else 1 end))::int
$$;

-- Elo. New players move twice as fast for their first 20 games.
create or replace function public.battle_delta(mine int, other int, games int, result numeric) returns int
language sql immutable set search_path = public as $$
  select round((case when games < 20 then 40 else 20 end) * (result - 1 / (1 + power(10, (other - mine) / 400.0))))::int
$$;

create or replace function public.battle_ms(t timestamptz) returns bigint
language sql immutable set search_path = public as $$
  select (extract(epoch from t) * 1000)::bigint
$$;

create or replace function public.battle_new_name() returns text
language sql volatile set search_path = public as $$
  select (array['勇敢的','安靜的','快樂的','認真的','聰明的','好奇的','溫柔的','機靈的'])[1 + floor(random() * 8)::int]
      || (array['水獺','石虎','黑熊','貓頭鷹','海豚','藍鵲','穿山甲','梅花鹿'])[1 + floor(random() * 8)::int]
      || lpad(floor(random() * 100)::int::text, 2, '0')
$$;

-- A computer opponent's name: the kind of nickname people pick for themselves, never a generated one with a number,
-- and never one a real player already uses.
create or replace function public.battle_bot_name() returns text
language sql volatile set search_path = public as $$
  select n from unnest(array[
    'Kevin','Amy','Jason','Ethan','Chloe','Ian','Vivian','Leo','Grace','Ryan','Annie','Max','Yuki','Eric','Joyce',
    'Wendy','Alan','Iris','Daniel','Sandy','小安','阿哲','柚子','布丁','小熊','阿凱','芋圓','小魚','豆花','阿翔',
    '小米','阿誠','奶茶','湯圓','小葵','阿宏','小晴','麻糬','阿瑋','小宇','睡不飽','想放假','背單字中','學測加油',
    '英文好難','今天也要讀書','高三生存中','單字狂','早八戰士','考前衝刺','三分鐘熱度','珍奶續命','不想早起','讀書好累'
  ]) as n
  where not exists (select 1 from juango_battle_players p where lower(p.name) = lower(n))
  order by random() limit 1
$$;

-- Creates the caller's player on first use. p_level is the 18-question level test's result, or null when the
-- app hasn't had the test done yet. The first time a level comes in it is recorded, and the rating is raised to
-- that level's start if it was lower (players from before the test was required started from 第 3 級).
alter table public.juango_battle_players add column if not exists placed_level smallint;



create or replace function public.battle_player(p_level int) returns public.juango_battle_players
language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  -- greatest() skips nulls, so an untested player (null) has to be kept null by hand
  lv int := case when p_level is null then null else least(6, greatest(1, p_level)) end;
  p  public.juango_battle_players;
begin
  if me is null then raise exception '請先登入'; end if;
  insert into juango_battle_players (user_id, name, rating, placed_level)
  values (me, battle_new_name(), battle_start_rating(lv), lv)
  on conflict (user_id) do nothing;
  if lv is not null then
    update juango_battle_players set placed_level = lv, rating = greatest(rating, battle_start_rating(lv))
    where user_id = me and placed_level is null;
  end if;
  select * into p from juango_battle_players where user_id = me;
  return p;
end $$;

-- Matching, rooms and joining need the level test done.
create or replace function public.battle_ready(p_level int) returns public.juango_battle_players
language plpgsql security definer set search_path = public as $$
declare p public.juango_battle_players := battle_player(p_level);
begin
  if p.placed_level is null then raise exception '請先完成 18 題程度測驗'; end if;
  return p;
end $$;

-- ------------------------------------------------------------------ starting a match

-- Two words clash when a player could fairly pick either: a shared meaning, the same meaning once 使/被/把 and
-- 的/地 are dropped, or one shown meaning inside the other's (二字以上), e.g. 痛苦 / 痛苦的, 興奮的 / 令人興奮的.








-- Rounds 1-3 are at the pair's rank, the last two one level harder.


-- Looks for an opponent; the app calls this about once a second while waiting.


create or replace function public.battle_cancel_find() returns void
language sql security definer set search_path = public as $$
  delete from public.juango_battle_queue where user_id = auth.uid() and match_id is null
$$;

-- Friend match: makes a room with a 6-character code. Friend matches never change ratings.




-- ------------------------------------------------------------------ playing



-- Moves a match forward. There is no background job: every state request and answer runs this.


-- Everything the caller's screen needs. The right answer is only included once a round has closed.


-- The screen polls this about twice a second during a match.
create or replace function public.battle_state(p_match uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  t  timestamptz := clock_timestamp();
begin
  update juango_battle_matches set
    p1_seen = case when p1 = me then t else p1_seen end,
    p2_seen = case when p2 = me then t else p2_seen end
  where id = p_match and status <> 'finished' and me in (p1, p2);
  perform battle_advance(p_match);
  return battle_view(p_match);
end $$;

-- p_ms is the time the phone measured. It is trusted only within one second of what the server saw,
-- which makes up for a slow connection without letting anyone claim an instant answer.


-- Leaving a room closes it; leaving a running match loses it.




-- Lets a player choose the name opponents see.


-- ------------------------------------------------------------------ access

revoke all on public.juango_battle_players, public.juango_battle_words, public.juango_battle_matches, public.juango_battle_rounds,
  public.juango_battle_queue from public, anon, authenticated;

do $$
declare f text;
begin
  for f in select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname like 'battle\_%' loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $$;

grant execute on function public.battle_cancel_find(), public.battle_state(uuid) to authenticated;

-- 上面的迴圈也會收回後面幾個檔（battle_ranked／battle_social／battle_lobby）的函式，
-- 重跑這個檔時把 App 會呼叫的還回去（和 16_對戰權限.sql 同一份清單；還沒建立的函式自動跳過）
do $$
declare f text;
begin
  for f in select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname = any (array[
             'battle_rematch', 'battle_board', 'battle_report', 'battle_block', 'battle_blocked', 'battle_unblock',
             'battle_set_hidden', 'battle_dev_limit', 'battle_retest_done',
             'battle_room_add_bot', 'battle_room_set_public', 'battle_public_rooms', 'battle_join_public',
             'battle_add_friend', 'battle_remove_friend', 'battle_friend_list', 'battle_tier_detail',
             'battle_room_state', 'battle_room_ready', 'battle_room_start', 'battle_room_kick',
             'battle_room_invite', 'battle_my_invites', 'battle_invite_dismiss', 'battle_room_invited'])
  loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
