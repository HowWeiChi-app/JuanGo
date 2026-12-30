-- 監控後台（本機 juango-monitor.html）的資料，搭配 Edge Function admin-monitor。
-- 在 12、21、31、49、50、55 之後執行，可以重跑。只有 service_role 能執行。
-- AI 的 day_used／week_used 和上限是花費（微美元），calls 是問 AI 的次數。看 50_AI額度.sql 的 ai_limits()、ai_used()。
-- 2026-12-22 之前用每月格式（YYYY-MM）記的舊紀錄只算進「本月」，不影響今日和本週。

CREATE OR REPLACE FUNCTION public.juango_monitor_stats()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_today date := (now() at time zone 'Asia/Taipei')::date;
  v_day_start timestamptz := v_today::timestamp at time zone 'Asia/Taipei';
  v_day_end timestamptz := v_day_start + interval '1 day';
  v_month text := to_char(now() at time zone 'Asia/Taipei', 'YYYY-MM');
  v_result jsonb;
begin
  select jsonb_build_object(
    'generated_at', now(),
    'users_total', (select count(*) from auth.users),
    'users_new_7d', (select count(*) from auth.users where created_at >= now() - interval '7 days'),
    'users_new_30d', (select count(*) from auth.users where created_at >= now() - interval '30 days'),
    'users_daily_14d', (
      select coalesce(jsonb_agg(jsonb_build_object('day', d.day::date, 'count', coalesce(u.cnt, 0)) order by d.day), '[]'::jsonb)
      from generate_series(v_today - 13, v_today, interval '1 day') as d(day)
      left join (
        select (created_at at time zone 'Asia/Taipei')::date as day, count(*) as cnt
        from auth.users
        where created_at >= (v_today - 13)::timestamp at time zone 'Asia/Taipei'
        group by 1
      ) u on u.day = d.day::date
    ),
    'battles_today', (select count(*) from juango_battle_matches where created_at >= v_day_start and created_at < v_day_end),
    'battles_7d', (select count(*) from juango_battle_matches where created_at >= now() - interval '7 days'),
    'battles_playing_now', (select count(*) from juango_battle_matches where status = 'playing' and created_at >= now() - interval '15 minutes' and greatest(p1_seen, case when p2 is null then p1_seen else p2_seen end) >= now() - interval '30 seconds'),
    'battles_playing_human_now', (select count(*) from juango_battle_matches where status = 'playing' and p2 is not null and created_at >= now() - interval '15 minutes' and greatest(p1_seen, p2_seen) >= now() - interval '30 seconds'),
    'battles_playing_computer_now', (select count(*) from juango_battle_matches where status = 'playing' and p2 is null and bot_name is not null and created_at >= now() - interval '15 minutes' and p1_seen >= now() - interval '30 seconds'),
    'battles_playing_stale', (select count(*) from juango_battle_matches where status = 'playing' and not (created_at >= now() - interval '15 minutes' and greatest(p1_seen, case when p2 is null then p1_seen else p2_seen end) >= now() - interval '30 seconds')),
    'ai_calls_month', (select coalesce(sum(calls), 0) from juango_ai_usage where left(month, 7) = v_month),
    'ai_calls_today', (select coalesce(sum(calls), 0) from juango_ai_usage where month = v_today::text),
    'ai_cache_entries', (select count(*) from juango_ai_cache),
    'ai_cache_new_today', (select count(*) from juango_ai_cache where created_at >= v_day_start and created_at < v_day_end),
    'ai_cache_hit_rate', null,
    'word_reports_pending', (select count(*) from juango_word_reports where status = 'pending'),
    'books_pending', (select count(*) from juango_book_submissions where status = 'pending'),
    -- AI 判定不雅的只自動換玩家；群組、清單、投稿還在用的也要人工處理
    'names_unsure', (select count(*) from juango_name_checks c where c.verdict = 'unsure'
      or (c.verdict = 'bad' and exists (select 1 from name_scan_sources() s where s.text = c.text))),
    'promo_pending', (select count(*) from promo_claims where status = 'pending'),
    'beta_waiting', (select count(*) from beta_applicants where app = 'juango' and pro_granted_at is null and ignored_at is null),
    'nicknames_pending', (select count(distinct nickname) from juango_nickname_reports where status in ('pending', 'locked')),
    'dev_reports_pending', (select count(*) from juango_dev_reports where done_at is null),
    'contact_pending', (select count(*) from contact_messages where done_at is null),
    'dev_reports_7d', (select count(*) from juango_dev_reports where created_at >= now() - interval '7 days'),
    'contact_messages_7d', (select count(*) from contact_messages where created_at >= now() - interval '7 days'),
    'subscriptions_active', (select count(*) from user_subscriptions where status in ('active', 'grace')),
    'db_size_bytes', pg_database_size(current_database())
  ) into v_result;
  return v_result;
end;
$function$;

CREATE OR REPLACE FUNCTION public.juango_monitor_players(p_limit integer DEFAULT 25, p_offset integer DEFAULT 0, p_search text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_limit int := least(greatest(coalesce(p_limit, 25), 1), 100);
  v_offset int := greatest(coalesce(p_offset, 0), 0);
  v_search text := '%' || replace(replace(replace(coalesce(trim(p_search), ''), '\', '\\'), '%', '\%'), '_', '\_') || '%';
  v_month text := to_char(now() at time zone 'Asia/Taipei', 'YYYY-MM');
  v_total bigint;
  v_rows jsonb;
begin
  select count(*) into v_total
  from auth.users u
  left join juango_battle_players p on p.user_id = u.id
  where coalesce(trim(p_search), '') = '' or u.email ilike v_search escape '\' or coalesce(p.name, '') ilike v_search escape '\' or coalesce(p.pid, '') ilike v_search escape '\';
  -- 照本季積分排，沒打過排位的排後面（新註冊的在前）
  select coalesce(jsonb_agg(row_data order by rating desc nulls last, created_at desc), '[]'::jsonb) into v_rows
  from (
    select u.created_at, r.rating,
      jsonb_build_object(
        'user_id', u.id, 'banned', coalesce(u.banned_until > now(), false),
        'gift_until', (select e.expires_at from entitlements e where e.user_id = u.id and e.entitlement = 'juango_pro' and e.status = 'active' and e.expires_at > now()),
        'phones', (select count(*) from juango_push_tokens k where k.user_id = u.id),
        'id', upper(p.pid), 'email', u.email, 'name', p.name,
        'dev', (t.user_id is not null), 'dev_note', t.note,
        'pro', case when public.gos_pro_expires_at(u.id) is not null then 'GOs PRO' when public.juango_pro_expires_at(u.id) is not null then '捲字 Pro' end,
        'pro_expires', greatest(public.gos_pro_expires_at(u.id), public.juango_pro_expires_at(u.id)),
        'placed_level', p.placed_level, 'rating', r.rating,
        'ranked_locked', p.ranked_locked, 'ranked_reason', p.ranked_lock_reason,
        'old_names', (select coalesce(jsonb_agg(h.name order by h.until desc), '[]'::jsonb)
                        from juango_battle_name_history h where h.user_id = u.id and h.name is distinct from p.name),
        'season_games', r.games, 'season_wins', r.wins, 'season_losses', r.losses, 'season_draws', r.draws,
        'games', p.games, 'wins', p.wins, 'losses', p.losses, 'draws', p.draws,
        'ai_calls_month', coalesce(a.calls, 0),
        'ai_day_used', w.day_used, 'ai_week_used', w.week_used,
        'ai_remaining_default', greatest(l.week_limit - w.week_used, 0),
        'last_backup', b.updated_at, 'last_sign_in', u.last_sign_in_at, 'created_at', u.created_at
      ) as row_data
    from auth.users u
    left join juango_battle_players p on p.user_id = u.id
    left join juango_dev_testers t on t.user_id = u.id
    left join juango_user_backups b on b.user_id = u.id
    left join juango_battle_ratings r on r.user_id = u.id and r.season = public.battle_season()
    left join lateral (select sum(calls) as calls from juango_ai_usage where user_id = u.id and left(month, 7) = v_month) a on true
    cross join lateral ai_used(u.id) w
    cross join ai_limits() l
    where coalesce(trim(p_search), '') = '' or u.email ilike v_search escape '\' or coalesce(p.name, '') ilike v_search escape '\' or coalesce(p.pid, '') ilike v_search escape '\'
    order by r.rating desc nulls last, u.created_at desc
    limit v_limit offset v_offset
  ) s;
  return jsonb_build_object('total', v_total, 'limit', v_limit, 'offset', v_offset, 'month', v_month, 'ai_limit_default', (select week_limit from ai_limits()), 'ai_day_limit', (select day_limit from ai_limits()), 'ai_week_limit', (select week_limit from ai_limits()), 'rows', v_rows);
end;
$function$;

create or replace function public.juango_monitor_api_usage(p_limit integer default 25, p_offset integer default 0) returns jsonb
language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_limit int := least(greatest(coalesce(p_limit, 25), 1), 100);
  v_offset int := greatest(coalesce(p_offset, 0), 0);
  v_month text := to_char(now() at time zone 'Asia/Taipei', 'YYYY-MM');
  v_today date := (now() at time zone 'Asia/Taipei')::date;
  v_day_start timestamptz := v_today::timestamp at time zone 'Asia/Taipei';
  v_result jsonb;
begin
  -- 有本月用量，或這週還有用量（週一在上個月）的人
  with u as (
    select a.user_id, coalesce(sum(a.calls) filter (where left(a.month, 7) = v_month), 0)::int as calls
    from juango_ai_usage a where left(a.month, 7) = v_month or (length(a.month) = 10 and a.month >= to_char(date_trunc('week', v_today), 'YYYY-MM-DD'))
    group by a.user_id
  ), x as (
    select u.*, w.day_used, w.week_used, l.day_limit, l.week_limit,
           greatest(w.day_used * 100.0 / l.day_limit, w.week_used * 100.0 / l.week_limit) as pct
    -- 額度可以設成 0，除的時候至少當 1
    from u cross join lateral ai_used(u.user_id) w cross join (select greatest(day_limit, 1) as day_limit, greatest(week_limit, 1) as week_limit from ai_limits()) l
  )
  select jsonb_build_object(
    'month', v_month, 'day_limit', (select day_limit from ai_limits()), 'week_limit', (select week_limit from ai_limits()),
    'limit_default', (select week_limit from ai_limits()),
    'total_calls', coalesce((select sum(calls) from x), 0),
    'today_calls', coalesce((select sum(day_used) from x), 0),
    'week_calls', coalesce((select sum(week_used) from x), 0),
    'active_users', (select count(*) from x where calls > 0),
    'near_quota_users', (select count(*) from x where pct >= 80),
    'over_quota_users', (select count(*) from x where pct >= 100),
    'cache_entries', (select count(*) from juango_ai_cache),
    'cache_new_today', (select count(*) from juango_ai_cache where created_at >= v_day_start and created_at < v_day_start + interval '1 day'),
    'total', (select count(*) from x), 'limit', v_limit, 'offset', v_offset,
    'rows', coalesce((select jsonb_agg(row_data order by pct desc, calls desc, email) from (
      select x.pct, x.calls, au.email, jsonb_build_object('id', upper(p.pid), 'email', au.email, 'name', p.name, 'calls', x.calls,
        'day_used', x.day_used, 'week_used', x.week_used,
        'day_percent', round(x.day_used * 100.0 / x.day_limit, 1), 'week_percent', round(x.week_used * 100.0 / x.week_limit, 1),
        'remaining_default', greatest(x.week_limit - x.week_used, 0), 'used_percent_default', round(x.week_used * 100.0 / x.week_limit, 1)) as row_data
      from x join auth.users au on au.id = x.user_id left join juango_battle_players p on p.user_id = x.user_id
      order by x.pct desc, x.calls desc, au.email limit v_limit offset v_offset) s), '[]'::jsonb)
  ) into v_result;
  return v_result;
end;
$function$;

CREATE OR REPLACE FUNCTION public.juango_monitor_battles(p_limit integer DEFAULT 25, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_limit int := least(greatest(coalesce(p_limit, 25), 1), 100);
  v_offset int := greatest(coalesce(p_offset, 0), 0);
begin
  return jsonb_build_object(
    'total', (select count(*) from juango_battle_matches),
    'limit', v_limit, 'offset', v_offset,
    'rows', coalesce((
      select jsonb_agg(row_data order by created_at desc)
      from (
        select m.created_at,
          jsonb_build_object(
            'created_at', m.created_at, 'finished_at', m.finished_at, 'season', m.season,
            'rated', m.rated, 'status', m.status,
            'p1_name', coalesce(a.name, '?'), 'p2_name', coalesce(b.name, m.bot_name, '?'),
            'is_bot', (m.p2 is null and m.bot_name is not null),
            'p1_score', m.p1_score, 'p2_score', m.p2_score,
            'winner_name', case when m.winner is null then null when m.winner = m.p1 then a.name else coalesce(b.name, m.bot_name) end,
            'p1_delta', m.p1_delta, 'p2_delta', m.p2_delta, 'reason', m.reason, 'code', m.code
          ) as row_data
        from juango_battle_matches m
        left join juango_battle_players a on a.user_id = m.p1
        left join juango_battle_players b on b.user_id = m.p2
        order by m.created_at desc
        limit v_limit offset v_offset
      ) s
    ), '[]'::jsonb)
  );
end;
$function$;

-- table、key 給後台打開或刪除那一筆（key 的算法和 63 的 admin_data_show 一樣）
CREATE OR REPLACE FUNCTION public.juango_monitor_reports(p_limit integer DEFAULT 25, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_limit int := least(greatest(coalesce(p_limit, 25), 1), 100);
  v_offset int := greatest(coalesce(p_offset, 0), 0);
begin
  return jsonb_build_object(
    'total', (select count(*) from juango_word_reports) + (select count(*) from juango_dev_reports) + (select count(*) from contact_messages),
    'word_pending', (select count(*) from juango_word_reports where status = 'pending'),
    'limit', v_limit, 'offset', v_offset,
    'rows', coalesce((
      select jsonb_agg(row_data order by created_at desc)
      from (
        select created_at, row_data from (
          select w.created_at,
            jsonb_build_object('kind', '單字回報', 'table', 'juango_word_reports', 'id', w.id, 'key', md5(jsonb_build_object('id', w.id)::text), 'report_kind', w.kind, 'note', w.note, 'snapshot', w.snapshot,
              'created_at', w.created_at, 'name', p.name, 'title', w.word,
              'detail', concat_ws(' · ', w.kind, nullif(w.note, '')), 'status', w.status,
              'platform', w.platform, 'version', w.app_version) as row_data
          from juango_word_reports w left join juango_battle_players p on p.user_id = w.user_id
          union all
          select d.created_at,
            jsonb_build_object('kind', '問題回報', 'table', 'juango_dev_reports', 'id', d.id, 'key', md5(jsonb_build_object('id', d.id)::text),
              'created_at', d.created_at, 'name', p.name,
              'title', concat_ws(' ', d.app, d.version, d.build), 'detail', left(d.message, 500),
              'status', case when d.done_at is null then 'pending' else 'fixed' end, 'platform', d.platform, 'version', d.version)
          from juango_dev_reports d left join juango_battle_players p on p.user_id = d.user_id
          union all
          select c.created_at,
            jsonb_build_object('kind', '聯絡表單', 'table', 'contact_messages', 'id', c.id, 'key', md5(jsonb_build_object('id', c.id)::text),
              'created_at', c.created_at, 'name', c.nickname,
              'title', concat_ws(' · ', c.app, c.topic), 'detail', left(c.message, 500),
              'status', case when c.done_at is null then 'pending' else 'fixed' end, 'platform', null, 'version', null)
          from contact_messages c
        ) all_reports
        order by created_at desc
        limit v_limit offset v_offset
      ) s
    ), '[]'::jsonb)
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.juango_monitor_system()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  return jsonb_build_object(
    'generated_at', now(),
    'db_size_bytes', pg_database_size(current_database()),
    'users_total', (select count(*) from auth.users),
    'players_total', (select count(*) from juango_battle_players),
    'backups_total', (select count(*) from juango_user_backups),
    'books_total', (select count(*) from juango_books where deleted_at is null),
    'lessons_total', (select count(*) from juango_lessons where deleted_at is null),
    'shared_lists_active', (select count(*) from juango_shared_lists where expires_at > now()),
    'queue_now', (select count(*) from juango_battle_queue where last_seen >= now() - interval '1 minute'),
    'matches_total', (select count(*) from juango_battle_matches),
    'cache_entries', (select count(*) from juango_ai_cache)
  );
end;
$function$;

revoke all on function public.juango_monitor_stats(),
  public.juango_monitor_players(int, int, text),
  public.juango_monitor_api_usage(int, int),
  public.juango_monitor_battles(int, int),
  public.juango_monitor_reports(int, int),
  public.juango_monitor_system() from public, anon, authenticated;
grant execute on function public.juango_monitor_stats(),
  public.juango_monitor_players(int, int, text),
  public.juango_monitor_api_usage(int, int),
  public.juango_monitor_battles(int, int),
  public.juango_monitor_reports(int, int),
  public.juango_monitor_system() to service_role;
