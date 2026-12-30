-- 活動徽章：在後台「活動」分頁設定，不用改 App。可以重跑。搭配 functions/beta-admin（驗過後台密碼才呼叫）。
--
-- App 同步完後呼叫 my_badges()，拿到的是整枚徽章（名稱、說明、圖案、慶祝畫面的文字和彩帶），App 只負責畫。
-- 所以換圖案、加活動、改條件都只動這裡和後台；1.1.0 (13) 之前的版本不會問，也就看不到。
--
-- 流程：存草稿 → 先發給自己（只有開發帳號看得到，不管符不符合條件）→ 手機真的看過 → 發給所有人（可以預約）→ 停止發送。
-- 已經拿到的徽章停止發送後還在。

create table if not exists public.juango_badge_events (
  id         bigint generated always as identity primary key,
  title      text not null check (char_length(title) between 1 and 12),
  note       text not null check (char_length(note) between 1 and 40),      -- 點徽章看到的說明
  back       text not null default '' check (char_length(back) <= 4),       -- 徽章背面
  look       int  not null default 3 check (look between 1 and 5),          -- 外框，和成就徽章的等級同一套
  color      text not null check (color ~ '^#[0-9A-Fa-f]{6}$'),
  art        jsonb not null check (jsonb_typeof(art) = 'array'),            -- 圖層，格式見 tools/badges/build.py；內容由 beta-admin 檢查
  party      jsonb,                                                         -- 慶祝畫面 {title, sub, confetti, enter, turns}；空的就安靜地發
  form       jsonb not null default '{}',                                   -- 後台表單選了哪張圖，修改時帶回去
  need       text not null check (need in ('any', 'practice', 'battle', 'login')),
  times      int  not null default 1 check (times between 1 and 1000),      -- 練習算天數，對戰算場數，any 是兩個加起來
  from_at    timestamptz not null,
  to_at      timestamptz not null check (to_at > from_at),                  -- 不含這一刻
  opens_at   timestamptz not null default now(),                            -- 這個時間後手機才拿得到
  state      text not null default 'draft' check (state in ('draft', 'live', 'stopped')),
  tested_at  timestamptz,                                                   -- 按過「先發給自己」
  seen_at    timestamptz,                                                   -- 開發帳號的手機拿到了
  rev        int  not null default 0,                                       -- 每按一次「先發給自己」加一，動畫會再播
  created_at timestamptz not null default now()
);
comment on table public.juango_badge_events is '[捲字] 活動徽章：圖案、文字、條件和期間';

create table if not exists public.juango_badge_awards (
  user_id   uuid not null references auth.users on delete cascade,
  event_id  bigint not null references public.juango_badge_events on delete cascade,
  earned_at timestamptz not null default now(),
  played_at timestamptz,                                                    -- 播過慶祝動畫：記在帳號上，重裝或換手機不會再播
  primary key (user_id, event_id)
);
comment on table public.juango_badge_awards is '[捲字] 活動徽章：誰拿到哪一枚';
create index if not exists juango_badge_awards_event on public.juango_badge_awards (event_id);

-- 沒有 policy：App 只能透過 my_badges()
alter table public.juango_badge_events enable row level security;
alter table public.juango_badge_awards enable row level security;
revoke all on public.juango_badge_events, public.juango_badge_awards from public, anon, authenticated;

-- 符合條件的人。看的是練習和對戰當時的時間，不是現在：活動結束後才更新 App、才同步的人一樣拿得到。
-- 備份是 App 上傳的，內容不能相信：日期（2026-12-25T08:00:00Z）先當文字比，再用 make_interval 算台灣的日子，壞掉的不會讓整個查詢失敗。
create or replace function public.badge_event_users(p_event bigint, p_user uuid default null) returns setof uuid
language sql stable security definer set search_path = public as $$
  with e as (select *, to_char(from_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI') as a, to_char(to_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI') as z
               from juango_badge_events where id = p_event),
  practice as (
    select b.user_id as u, count(distinct (timestamp '2000-01-01' + make_interval(
             years => left(d.v, 4)::int - 2000, months => substr(d.v, 6, 2)::int - 1, days => substr(d.v, 9, 2)::int - 1, hours => substr(d.v, 12, 2)::int + 8))::date) as n
      from e, juango_user_backups b
      cross join lateral jsonb_array_elements(case when jsonb_typeof(b.data->'logs') = 'array' then b.data->'logs' else '[]' end) x
      cross join lateral (select x->>'date' as v) d
     where e.need in ('any', 'practice') and (p_user is null or b.user_id = p_user)
       and d.v ~ '^\d{4}-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])T([01]\d|2[0-3]):[0-5]\d'
       and d.v >= e.a collate "C" and d.v < e.z collate "C"
     group by 1),
  -- 對戰：打完的，或中途離開但自己有作答的；配對到卻兩邊都沒作答的不算
  battle as (
    select s.u, count(*) as n
      from e, juango_battle_matches m
      cross join lateral (values (m.p1, m.p1_score, true), (m.p2, m.p2_score, false)) s(u, score, first)
     where e.need in ('any', 'battle') and s.u is not null and (p_user is null or (p_user in (m.p1, m.p2) and s.u = p_user))
       and m.created_at >= e.from_at and m.created_at < e.to_at
       and (m.reason = 'score' or s.score > 0
            or exists (select 1 from juango_battle_rounds r where r.match_id = m.id
                        and case when s.first then r.p1_pick else r.p2_pick end is not null))
     group by 1)
  select t.u from (select * from practice union all select * from battle) t, e group by t.u, e.times having sum(t.n) >= e.times
  union
  select p_user from e where e.need = 'login' and p_user is not null and now() >= e.from_at and now() < e.to_at
$$;

-- App 看得懂的一枚；rev 換了慶祝動畫會再播一次
create or replace function public.badge_payload(v public.juango_badge_events) returns jsonb
language sql immutable set search_path = public as $$
  select jsonb_build_object('id', 'event-' || v.id, 'title', v.title, 'note', v.note, 'back', v.back, 'look', v.look, 'color', v.color, 'art', v.art,
    'party', case when v.party is null then null else v.party || jsonb_build_object('rev', case when v.state = 'draft' then 'test' || v.rev else 'live' end) end)
$$;

create or replace function public.badge_step(v public.juango_badge_events) returns text
language sql stable set search_path = public as $$
  select case when v.state = 'live' and v.opens_at > now() then 'scheduled' when v.state <> 'draft' then v.state
              when v.seen_at is not null then 'seen' when v.tested_at is not null then 'sent' else 'draft' end
$$;

-- 拿到的，加上開跑過、沒拿到的（earned 是 false，App 顯示灰色圖示；活動結束後還在，停止發送才收掉）。沒登入也能問。
-- 播過慶祝動畫的 party 是空的。
create or replace function public.my_badges() returns jsonb
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); tester boolean; e record;
begin
  for e in select id from juango_badge_events v where me is not null and state = 'live' and opens_at <= now()
             and not exists (select 1 from juango_badge_awards a where a.event_id = v.id and a.user_id = me) loop
    insert into juango_badge_awards (user_id, event_id) select u, e.id from badge_event_users(e.id, me) u on conflict do nothing;
  end loop;
  tester := exists (select 1 from juango_dev_testers t where t.user_id = me);
  if tester then
    update juango_badge_events set seen_at = now() where state = 'draft' and tested_at is not null and seen_at is null;
  end if;
  return coalesce((
    select jsonb_agg(badge_payload(v) || jsonb_build_object('earned', a.user_id is not null or v.state = 'draft', 'ended', v.to_at <= now())
             || case when a.played_at is null then '{}'::jsonb else '{"party": null}' end order by coalesce(a.earned_at, now()), v.id)
      from juango_badge_events v left join juango_badge_awards a on a.event_id = v.id and a.user_id = me
     where (a.user_id is not null and v.state <> 'draft' and v.opens_at <= now())
        or (tester and v.state = 'draft' and v.tested_at is not null)
        or (v.state = 'live' and v.opens_at <= now() and v.from_at <= now())), '[]');
end $$;

-- App 播完慶祝動畫回報；沒網路時 App 下次再報
create or replace function public.badge_played(p_id text) returns void
language sql security definer set search_path = public as $$
  update juango_badge_awards set played_at = now() where user_id = auth.uid() and 'event-' || event_id = p_id and played_at is null
$$;

-- 開發者選項的「活動徽章」頁：後台所有活動，點了就能看動畫。只給開發帳號，其他人拿到空的。
-- 草稿在這裡看到也算看過，不用另外按「先發給自己」
create or replace function public.dev_badges() returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from juango_dev_testers t where t.user_id = auth.uid()) then return '[]'; end if;
  update juango_badge_events set seen_at = now() where state = 'draft' and seen_at is null;
  return coalesce((select jsonb_agg(badge_payload(v) || jsonb_build_object('step', badge_step(v)) order by v.id desc) from juango_badge_events v), '[]');
end $$;

-- ---------- 後台 ----------
create or replace function public.admin_badge_list() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(v) || jsonb_build_object(
           'awarded', (select count(*) from juango_badge_awards a where a.event_id = v.id),
           'step', badge_step(v)) order by v.id desc), '[]')
    from juango_badge_events v
$$;

-- p_id 空的是新活動。草稿改了要重新給自己看過；發送中和已停止的只改得動外觀和文字，條件不能改
create or replace function public.admin_badge_save(p_id bigint, p jsonb) returns bigint
language plpgsql security definer set search_path = public as $$
declare r juango_badge_events := jsonb_populate_record(null::juango_badge_events, p); out_id bigint;
begin
  if p_id is null then
    insert into juango_badge_events (title, note, back, look, color, art, party, form, need, times, from_at, to_at)
    values (r.title, r.note, coalesce(r.back, ''), r.look, r.color, r.art, nullif(r.party, 'null'), coalesce(r.form, '{}'), r.need, r.times, r.from_at, r.to_at)
    returning id into out_id;
    return out_id;
  end if;
  update juango_badge_events v
     set title = r.title, note = r.note, back = coalesce(r.back, ''), look = r.look, color = r.color, art = r.art, party = nullif(r.party, 'null'), form = coalesce(r.form, '{}'),
         need = case when v.state = 'draft' then r.need else v.need end, times = case when v.state = 'draft' then r.times else v.times end,
         from_at = case when v.state = 'draft' then r.from_at else v.from_at end, to_at = case when v.state = 'draft' then r.to_at else v.to_at end,
         tested_at = case when v.state = 'draft' then null else v.tested_at end, seen_at = case when v.state = 'draft' then null else v.seen_at end
   where v.id = p_id returning id into out_id;
  return out_id;
end $$;

-- 先發給自己；再按一次會重播動畫
create or replace function public.admin_badge_test(p_id bigint) returns text
language plpgsql security definer set search_path = public as $$
begin
  update juango_badge_events set tested_at = now(), seen_at = null, rev = rev + 1 where id = p_id and state = 'draft';
  return case when found then 'ok' else 'state' end;
end $$;

-- 發給所有人，p_at 是預約時間。現在就符合的人先記下來：之後刪掉紀錄也不會漏；時間到之前手機拿不到
create or replace function public.admin_badge_release(p_id bigint, p_at timestamptz default null) returns text
language plpgsql security definer set search_path = public as $$
begin
  -- 登入就有的只看現在的時間，活動結束後才開放就沒有人拿得到
  if exists (select 1 from juango_badge_events where id = p_id and state = 'draft' and need = 'login' and to_at <= greatest(coalesce(p_at, now()), now())) then return 'late'; end if;
  update juango_badge_events set state = 'live', opens_at = greatest(coalesce(p_at, now()), now())
   where id = p_id and state = 'draft' and seen_at is not null;
  if not found then
    return case when exists (select 1 from juango_badge_events where id = p_id and state = 'draft') then 'unseen' else 'state' end;
  end if;
  insert into juango_badge_awards (user_id, event_id)
  select u, p_id from badge_event_users(p_id) u where exists (select 1 from auth.users a where a.id = u) on conflict do nothing;
  return 'ok';
end $$;

-- 停止發送：已經拿到的還在。還沒到預約時間的退回草稿
create or replace function public.admin_badge_stop(p_id bigint) returns text
language plpgsql security definer set search_path = public as $$
begin
  delete from juango_badge_awards a using juango_badge_events v where v.id = p_id and a.event_id = v.id and v.state = 'live' and v.opens_at > now();
  update juango_badge_events set state = case when opens_at > now() then 'draft' else 'stopped' end where id = p_id and state = 'live';
  return case when found then 'ok' else 'state' end;
end $$;

-- 停止的活動繼續發
create or replace function public.admin_badge_resume(p_id bigint) returns text
language plpgsql security definer set search_path = public as $$
begin
  update juango_badge_events set state = 'live' where id = p_id and state = 'stopped';
  return case when found then 'ok' else 'state' end;
end $$;

-- 只能刪草稿：發過的刪掉，大家的徽章會不見
create or replace function public.admin_badge_delete(p_id bigint) returns text
language plpgsql security definer set search_path = public as $$
begin
  delete from juango_badge_events where id = p_id and state = 'draft';
  return case when found then 'ok' else 'state' end;
end $$;

create or replace function public.admin_badge_count(p_id bigint) returns int
language sql stable security definer set search_path = public as $$ select count(*)::int from badge_event_users(p_id) u where exists (select 1 from auth.users a where a.id = u) $$;

do $$
declare f text;
begin
  revoke all on function public.badge_event_users(bigint, uuid) from public, anon, authenticated;
  revoke all on function public.badge_payload(public.juango_badge_events), public.badge_step(public.juango_badge_events) from public, anon, authenticated;
  revoke all on function public.my_badges(), public.dev_badges(), public.badge_played(text) from public, anon;
  grant execute on function public.my_badges(), public.dev_badges(), public.badge_played(text) to authenticated;
  grant execute on function public.my_badges() to anon;
  foreach f in array array['admin_badge_list()', 'admin_badge_save(bigint, jsonb)', 'admin_badge_test(bigint)', 'admin_badge_release(bigint, timestamptz)',
    'admin_badge_stop(bigint)', 'admin_badge_resume(bigint)', 'admin_badge_delete(bigint)', 'admin_badge_count(bigint)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to service_role', f);
  end loop;
end $$;
