-- 監控後台的「資料」分頁與使用者版本。只新增函式，不改任何表；只有 service_role（admin-monitor）能執行。可重跑。

-- 後台顯示用：把使用者 ID 換成「暱稱 · Email」
create or replace function public.juango_user_label(p_id uuid) returns text
language sql stable security definer set search_path = public as $$
  select case when u.id is null then '已刪除（' || left(p_id::text, 8) || '）'
    else coalesce(nullif(p.name, ''), '（無暱稱）') || ' · ' || coalesce(u.email, left(p_id::text, 8)) end
  from (select 1) one
  left join auth.users u on u.id = p_id
  left join juango_battle_players p on p.user_id = p_id
$$;

-- 把群組、課本、清單、活動的編號換成名稱（查不到就保留原值）
create or replace function public.juango_ref_label(p_key text, p_id text) returns text
language sql stable security definer set search_path = public as $$
  select coalesce(case p_key
    when 'group_id' then (select name from juango_groups where id::text = p_id)
    when 'book_id' then (select title from juango_books where id::text = p_id)
    when 'list_id' then (select name from juango_group_lists where id::text = p_id)
    when 'badge_event' then (select title from juango_badge_events where id::text = p_id)
  end, p_id)
$$;

-- 每個使用者在每種手機上的捲字版本。
-- iPhone：登入工作階段的 User-Agent 帶 build 號（JuanGo/13 CFNetwork…），換發權杖時會跟著更新。
-- Android：1.1.0 (13) 以前只有開通知的人回報版本（推播裝置表）；之後 User-Agent 帶 JuanGo-Android/版本。
-- 1.1.1 起兩邊都多帶完整版本和下載來源（source）：
--   iPhone「JuanGo/17 CFNetwork JuanGo-iOS/1.1.1 (17) appstore」（或 testflight、sideload），Android「JuanGo-Android/1.1.1 (17) play」（或 apk）。
create or replace function public.juango_monitor_versions() returns jsonb
language sql stable security definer set search_path = public as $$
with cur as (        -- 目前的版號，和它已登記過最大的 build（剛上傳、還沒登記的 build 是最大值＋1）
  select version, max(build) top from juango_testflight
  where version = (select version from juango_testflight order by created_at desc limit 1) group by version
), ua as (
  select s.user_id, s.user_agent a, coalesce(s.refreshed_at at time zone 'utc', s.updated_at, s.created_at) seen
  from auth.sessions s
), seen as (
  select ua.user_id, 'ios' platform,
    coalesce(
      substring(ua.a from 'JuanGo-iOS/([0-9.]+ \([0-9]+\))'),
      case when exists (select 1 from juango_testflight t, cur where t.version = cur.version and t.build = b.n)
             or b.n = (select top + 1 from cur)
           then (select version from cur) end || ' (' || b.n || ')',
      (select t.version || ' (' || b.n || ')' from juango_testflight t where t.build = b.n order by t.created_at desc limit 1),
      'build ' || b.n) version,
    ua.a ~ '^JuanGo[^/]*Dev' dev, ua.seen, substring(ua.a from 'JuanGo-iOS/[0-9.]+ \([0-9]+\) ([a-z]+)$') source
  from ua, lateral (select substring(ua.a from '^JuanGo[^/]*/([0-9]{1,6}) CFNetwork')::int n) b
  where b.n is not null
  union all
  select ua.user_id, 'android', substring(ua.a from '^JuanGo-Android/([0-9.]+ \([0-9]+\))'), false, ua.seen,
    substring(ua.a from '^JuanGo-Android/[0-9.]+ \([0-9]+\) ([a-z]+)$')
  from ua where ua.a ~ '^JuanGo-Android/'
  union all        -- 舊版 Android 只看得出是 Dart；要有捲字資料才算
  select ua.user_id, 'android', null, false, ua.seen, null from ua
  where ua.a like 'Dart/%' and (exists (select 1 from juango_user_backups x where x.user_id = ua.user_id)
                             or exists (select 1 from juango_battle_players x where x.user_id = ua.user_id))
  union all
  select t.user_id, t.platform, nullif(t.version, ''), false, t.updated_at, null
  from juango_push_tokens t where t.user_id is not null
), one as (
  select user_id, platform, max(seen) seen_at, bool_or(dev) dev,
    (array_agg(version order by seen desc) filter (where version is not null))[1] version,
    (array_agg(source order by seen desc) filter (where source is not null))[1] source
  from seen group by user_id, platform
)
select jsonb_build_object('rows', coalesce(jsonb_agg(jsonb_build_object(
    'user', juango_user_label(o.user_id), 'email', u.email, 'platform', o.platform,
    'version', o.version, 'source', o.source, 'dev', o.dev, 'seen_at', o.seen_at) order by o.seen_at desc), '[]'::jsonb))
from one o join auth.users u on u.id = o.user_id
$$;

-- 「資料」分頁：p_table 空白回每張表的筆數和最後變動時間；指定表名回內容（分頁、搜尋）。
-- 只能讀下面列出的表；hide 裡的欄位（權杖、雜湊、大型內容）不會送出。
create or replace function public.juango_monitor_table(
  p_table text default '', p_limit int default 25, p_offset int default 0, p_search text default ''
) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  spec constant jsonb := '{
    "juango_battle_players":{"o":"created_at"},
    "user_subscriptions":{"o":"updated_at"},
    "entitlements":{"o":"updated_at"},
    "juango_store_events":{"o":"received_at"},
    "juango_ai_usage":{"o":"month"},
    "juango_ai_cache":{"o":"created_at"},
    "juango_user_backups":{"o":"updated_at","hide":["data"],"size":"data"},
    "juango_online":{"o":"seen_at"},
    "juango_push_tokens":{"o":"updated_at","hide":["token"]},
    "juango_dev_testers":{"o":"added_at"},
    "deleted_accounts":{"o":"deleted_at","hide":["email_hash"]},
    "juango_battle_matches":{"o":"created_at","hide":["p1_breakdown","p2_breakdown"]},
    "juango_battle_ratings":{"o":"rating"},
    "juango_battle_friends":{"o":"created_at"},
    "juango_battle_blocks":{"o":"created_at"},
    "juango_battle_invites":{"o":"created_at"},
    "juango_battle_badges":{"o":"season"},
    "juango_books":{"o":"updated_at"},
    "juango_lessons":{"o":"updated_at"},
    "juango_shared_lists":{"o":"updated_at","hide":["data"]},
    "juango_groups":{"o":"created_at"},
    "juango_group_members":{"o":"joined_at"},
    "juango_book_submissions":{"o":"created_at"},
    "juango_book_catalog":{"o":"updated_at"},
    "juango_word_reports":{"o":"created_at","hide":["client_id","snapshot"]},
    "juango_dev_reports":{"o":"created_at","hide":["log"]},
    "contact_messages":{"o":"created_at","hide":["ip_hash"]},
    "juango_nickname_reports":{"o":"created_at"},
    "juango_name_checks":{"o":"checked_at"},
    "beta_applicants":{"o":"created_at","hide":["ip_hash"]},
    "promo_claims":{"o":"created_at","hide":["token_hash","proof_image_path"]},
    "promo_codes":{"o":"claimed_at","hide":["code"]},
    "juango_announcements":{"o":"created_at","hide":["cursor_id","cursor_for"]},
    "juango_badge_events":{"o":"created_at","hide":["art","party","form"]},
    "juango_badge_awards":{"o":"earned_at"},
    "juango_testflight":{"o":"created_at"},
    "juango_app_releases":{"o":"created_at"},
    "juango_whats_new":{"o":"created_at"},
    "juango_phrases":{"o":"updated_at"},
    "juango_senses":{"o":"updated_at"},
    "juango_group_lists":{"o":"created_at"},
    "juango_group_words":{"o":"added_at"},
    "juango_battle_bot_ratings":{"o":"rating"},
    "juango_battle_season_themes":{"o":"updated_at"},
    "juango_battle_exam_dates":{"o":"starts_on"},
    "juango_battle_rules":{"o":"id"},
    "juango_battle_banned_words":{"o":"word"}
  }';
  -- 這些欄位的 uuid 是使用者
  people constant text[] := array['user_id','p1','p2','winner','friend_id','blocker','blocked','reporter','target','owner','from_user','to_user','claimed_by','pro_user_id'];
  v_limit int := least(greatest(coalesce(p_limit, 25), 1), 100);
  v_offset int := greatest(coalesce(p_offset, 0), 0);
  v_like text := '%' || replace(replace(replace(trim(coalesce(p_search, '')), '\', '\\'), '%', '\%'), '_', '\_') || '%';
  k text; o jsonb; hide text[]; cols jsonb; n bigint; last text; out jsonb := '[]';
begin
  if coalesce(p_table, '') = '' then
    for k, o in select * from jsonb_each(spec) loop
      if to_regclass('public.' || k) is null then continue; end if;
      execute format('select count(*), max(%I)::text from public.%I', o->>'o', k) into n, last;
      out := out || jsonb_build_object('table', k, 'count', n, 'last',
        case when o->>'o' like '%\_at' then last end);
    end loop;
    return jsonb_build_object('tables', out);
  end if;
  o := spec->p_table;
  if o is null or to_regclass('public.' || p_table) is null then raise exception 'unknown table'; end if;
  hide := array(select jsonb_array_elements_text(coalesce(o->'hide', '[]')));
  select jsonb_agg(attname order by attnum) into cols from pg_attribute
  where attrelid = to_regclass('public.' || p_table) and attnum > 0 and not attisdropped and not attname = any(hide);
  if o ? 'size' then cols := cols || '["kb"]'; end if;
  execute format($q$
    with f as (
      select r, ord from (
        select (select jsonb_object_agg(e.key, case
                  when e.key = any($1) and jsonb_typeof(e.value) = 'string' and e.value #>> '{}' ~ '^[0-9a-f-]{36}$'
                    then to_jsonb(juango_user_label((e.value #>> '{}')::uuid))
                  when e.key in ('group_id', 'book_id', 'list_id') or (e.key = 'event_id' and $6 = 'juango_badge_awards')
                    then to_jsonb(juango_ref_label(case when e.key = 'event_id' then 'badge_event' else e.key end, e.value #>> '{}'))
                  when length(e.value::text) > 200 then to_jsonb(left(e.value #>> '{}', 160) || '…')
                  else e.value end)
                from jsonb_each((to_jsonb(t) - $2) || %s) e) r, t.%I ord
        from public.%I t
      ) s where $3 = '%%%%' or r::text ilike $3
    )
    select jsonb_build_object('total', (select count(*) from f), 'rows', coalesce(
      (select jsonb_agg(r order by ord desc nulls last) from (select r, ord from f order by ord desc nulls last limit $4 offset $5) x), '[]'))
  $q$,
    case when o ? 'size' then format('jsonb_build_object(''kb'', round(pg_column_size(t.%I) / 1024.0, 1))', o->>'size') else '''{}''::jsonb' end,
    o->>'o', p_table)
  into out using people, hide, v_like, v_limit, v_offset, p_table;
  return out || jsonb_build_object('cols', cols);
end $$;

revoke execute on function public.juango_user_label(uuid), public.juango_ref_label(text, text), public.juango_monitor_versions(),
  public.juango_monitor_table(text, int, int, text) from public, anon, authenticated;
grant execute on function public.juango_monitor_versions(), public.juango_monitor_table(text, int, int, text) to service_role;
