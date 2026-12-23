-- 配對時間改版（對應 對戰規則.json 的 match）：
-- 真人：配對範圍每秒擴大 20（原 10），前 10 秒擴大，之後 ±200。
-- 電腦：開始配對後 5 秒基礎，再加 3～6 秒（每次搜尋不同），即 8～11 秒（原 16 秒後再等 4～7 秒）。
-- 1) 規則改成新值（只換 match，其他規則不動）
update public.juango_battle_rules
set rules = jsonb_set(rules, '{match}',
  '{"start": 10, "grow": 20, "grow_s": 10, "wide": 200, "wide_s": 6, "bot_base": 5, "bot_s": [3, 6]}'::jsonb)
where id = 1;

-- 2) battle_find 讀 bot_base（與 07_排位賽.sql 相同，只改電腦時間那一行）
create or replace function public.battle_find(p_level int) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  rules  jsonb := battle_rules();
  mr     jsonb := rules->'match';
  me     public.juango_battle_players := battle_ready(p_level);
  mine   public.juango_battle_ratings;
  t      timestamptz := clock_timestamp();
  q      public.juango_battle_queue;
  other  public.juango_battle_queue;
  active uuid;
  width  int;
  waited int;
  counts boolean;
  mid    uuid;
  my_tier int;
  full_s int;
begin
  for active in select id from juango_battle_matches where status = 'playing' and me.user_id in (p1, p2) loop
    perform battle_advance(active);
    if exists (select 1 from juango_battle_matches where id = active and status = 'playing') then
      delete from juango_battle_queue where user_id = me.user_id;
      return jsonb_build_object('match', active);
    end if;
  end loop;

  perform battle_check_open();
  if exists (select 1 from juango_battle_players where user_id = me.user_id and ranked_locked) then
    raise exception '排位賽暫停中：%', (select battle_lock_text(ranked_lock_reason) from juango_battle_players where user_id = me.user_id);
  end if;
  mine := battle_rating(me.user_id);
  my_tier := battle_tier(mine.rating);

  insert into juango_battle_queue (user_id, rating, joined_at, last_seen) values (me.user_id, mine.rating, t, t)
  on conflict (user_id) do update
    set rating = excluded.rating, last_seen = t,
        joined_at = case when juango_battle_queue.last_seen < t - interval '5 seconds' then t else juango_battle_queue.joined_at end
  returning * into q;

  if q.match_id is not null then
    if exists (select 1 from juango_battle_matches where id = q.match_id and status = 'playing') then
      delete from juango_battle_queue where user_id = me.user_id;
      return jsonb_build_object('match', q.match_id);
    end if;
    update juango_battle_queue set match_id = null, joined_at = t where user_id = me.user_id returning * into q;
  end if;

  -- a new search needs a free match left today (Pro has no limit)
  if q.joined_at = t and coalesce(battle_free_left(me.user_id), 1) <= 0 then
    delete from juango_battle_queue where user_id = me.user_id;
    raise exception '免費版每天 % 場排名賽，升級 Pro 就不限場次', (rules->>'free_daily')::int;
  end if;

  delete from juango_battle_queue where last_seen < t - interval '30 seconds';

  waited := floor(extract(epoch from t - q.joined_at))::int;
  -- ±start widening by grow a second for grow_s seconds, then ±wide for wide_s seconds
  width := case when waited < (mr->>'grow_s')::int then (mr->>'start')::int + (mr->>'grow')::int * waited
                else (mr->>'wide')::int end;
  select * into other from juango_battle_queue o
  where o.user_id <> me.user_id and o.match_id is null and o.last_seen > t - interval '4 seconds'
    and abs(o.rating - mine.rating) <= width
    and not battle_blocked_between(o.user_id, me.user_id)
  order by abs(o.rating - mine.rating), (battle_tier(o.rating) = my_tier) desc, o.joined_at
  limit 1 for update skip locked;

  if not found then
    -- the computer comes bot_base + a random bot_s seconds after joining (8–11 s), a different amount each search
    full_s := (mr->>'bot_base')::int + (mr->'bot_s'->>0)::int;
    if waited < full_s + abs(hashtext(me.user_id::text || q.joined_at::text))
                         % ((mr->'bot_s'->>1)::int - (mr->'bot_s'->>0)::int + 1) then
      return jsonb_build_object('match', null, 'waited', waited);
    end if;
    insert into juango_battle_matches (rated, p1, bot_name, bot_rating)
    values (true, me.user_id, coalesce(battle_bot_name(me.user_id), battle_new_name()),
            greatest((rules->>'min_rating')::int, mine.rating + floor(random() * (2 * (rules->'bot'->>'rating_spread')::int + 1))::int
                     - (rules->'bot'->>'rating_spread')::int))
    returning id into mid;
    if (random() < 0.05 and not exists (select 1 from juango_battle_blocks b where b.blocker = me.user_id and b.bot_name = battle_boss_name()))
       or exists (select 1 from juango_battle_unlimited u where u.user_id = me.user_id and u.boss_next) then
      update juango_battle_unlimited set boss_next = false where user_id = me.user_id;
      update juango_battle_matches set bot_name = battle_boss_name(), bot_rating = round(bot_rating * 1.1)::int,
        boss = (array['要扛住喔', '我要把你當掉'])[1 + floor(random() * 2)::int]
      where id = mid;
    end if;
    perform battle_start(mid);
    delete from juango_battle_queue where user_id = me.user_id;
    return jsonb_build_object('match', mid);
  end if;

  -- the same pair counts toward ratings three times a day (Taiwan time)
  select count(*) < (rules->>'pair_daily_ranked')::int into counts from juango_battle_matches
  where rated and code is null and status <> 'waiting' and battle_local(created_at)::date = battle_local(t)::date
    and ((p1 = me.user_id and p2 = other.user_id) or (p1 = other.user_id and p2 = me.user_id));

  insert into juango_battle_matches (rated, p1, p2, note) values (counts, other.user_id, me.user_id, case when not counts then 'pair_limit' end)
  returning id into mid;
  perform battle_start(mid);
  update juango_battle_queue set match_id = mid where user_id = other.user_id;
  delete from juango_battle_queue where user_id = me.user_id;
  return jsonb_build_object('match', mid);
end $$;

