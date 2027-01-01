-- 賽季主題：2027 起每季可以有主題，影響出題（等級、考試字的比例）和賽季徽章名稱；學測前、會考後會換成考試主題。
-- 內容是 2027-01-01 從正式庫匯出的。要在 07_排位賽.sql 之後跑，可以重跑；重跑 07 會把 battle_make_round 和
-- battle_season_reset 換回沒有主題的版本，所以每次跑完 07 都要再跑本檔。
-- 五個主題預設都關著（enabled = false）；已經有的列不會被蓋掉，開關和日期以資料庫裡的為準。
-- juango_battle_word_tags 的資料（cap、gsat、heteronym）不在這裡：沒有標籤時主題照樣能跑，只是不會多出考試字。

create table if not exists public.juango_battle_season_themes (
  season_slot    int primary key check (season_slot between 1 and 6),
  theme_key      text not null unique,
  title_zh       text not null,
  exam_target    text not null,
  description_zh text,
  exam_tag       text,
  lv_min         int not null check (lv_min between 1 and 6),
  lv_max         int not null check (lv_max between 1 and 6),
  lv_blend       numeric not null default 0.3 check (lv_blend between 0 and 1),
  exam_share     numeric not null default 0.6 check (exam_share between 0 and 1),
  badge_name     text not null,
  enabled        boolean not null default false,
  updated_at     timestamptz not null default now()
);
create table if not exists public.juango_battle_exam_dates (
  exam_key  text not null check (exam_key in ('gsat', 'cap')),
  exam_year int not null,
  starts_on date not null,
  ends_on   date not null,
  note_zh   text,
  primary key (exam_key, exam_year),
  check (ends_on >= starts_on)
);
create table if not exists public.juango_battle_word_tags (
  term   text not null references public.juango_battle_words (term) on delete cascade,
  tag    text not null,
  weight numeric not null default 1,
  source text not null default 'lv_heuristic',
  primary key (term, tag)
);
create index if not exists battle_word_tags_tag on public.juango_battle_word_tags (tag, term);

alter table public.juango_battle_season_themes enable row level security;
alter table public.juango_battle_exam_dates enable row level security;
alter table public.juango_battle_word_tags enable row level security;
drop policy if exists "season themes public read" on public.juango_battle_season_themes;
create policy "season themes public read" on public.juango_battle_season_themes for select to anon, authenticated using (true);
drop policy if exists "exam dates public read" on public.juango_battle_exam_dates;
create policy "exam dates public read" on public.juango_battle_exam_dates for select to anon, authenticated using (true);

-- 1–4 是季；5（會考銜接）只在會考後到 6/30 之間用
insert into public.juango_battle_season_themes
  (season_slot, theme_key, title_zh, exam_target, description_zh, exam_tag, lv_min, lv_max, lv_blend, exam_share, badge_name) values
  (1, 'spring_foundation', '新春基礎季', '學測後・英檢與基礎', '學測後打好基礎，英檢與國中核心單字複習', null, 1, 3, 0.3, 0.30, '新春基礎'),
  (2, 'cap_final', '會考決戰季', '會考', '會考決戰，國中核心單字與高頻字', 'cap', 1, 2, 0.3, 0.65, '會考決戰'),
  (3, 'gsat_summer', '學測暑期季', '學測', '暑假學測衝刺起跑，高中核心單字', 'gsat', 3, 5, 0.3, 0.60, '學測暑期'),
  (4, 'gsat_final', '學測決戰季', '學測', '學測倒數，進階字與考古高頻字', 'gsat', 4, 6, 0.3, 0.70, '學測決戰'),
  (5, 'cap_bridge', '會考銜接季', '高中銜接', '會考後銜接高中，國中核心延伸到高中基礎字', 'gsat', 2, 3, 0.3, 0.40, '會考銜接')
on conflict do nothing;
insert into public.juango_battle_exam_dates (exam_key, exam_year, starts_on, ends_on, note_zh) values
  ('gsat', 2027, '2027-01-22', '2027-01-24', '116 學測'),
  ('cap', 2027, '2027-05-15', '2027-05-16', '116 會考')
on conflict do nothing;

-- 現在的主題：學測結束前是學測決戰，會考後到 6/30 是會考銜接，其他時候照季；關著的不算
create or replace function public.battle_active_theme() returns public.juango_battle_season_themes
language plpgsql stable security definer set search_path = public as $$
declare
  d    date := battle_local()::date;
  y    int  := extract(year from battle_local())::int;
  gsat_end date;
  cap_end  date;
  th   public.juango_battle_season_themes;
begin
  if y < 2027 then return th; end if;
  select ends_on into gsat_end from public.juango_battle_exam_dates
  where exam_key = 'gsat' and exam_year = y;
  select ends_on into cap_end from public.juango_battle_exam_dates
  where exam_key = 'cap' and exam_year = y;
  if gsat_end is not null and d >= make_date(y, 1, 1) and d <= gsat_end then
    select * into th from public.juango_battle_season_themes
    where theme_key = 'gsat_final' and enabled;
    if found then return th; end if;
  end if;
  if cap_end is not null and d > cap_end and d <= make_date(y, 6, 30) then
    select * into th from public.juango_battle_season_themes
    where theme_key = 'cap_bridge' and enabled;
    if found then return th; end if;
  end if;
  select * into th from public.juango_battle_season_themes
  where season_slot = split_part(battle_season(), '-S', 2)::int and enabled;
  return th;
end $$;
revoke all on function public.battle_active_theme() from public;
grant execute on function public.battle_active_theme() to anon, authenticated, service_role;

-- App 的賽季卡片讀這個（BattleSeason.swift、battle_season.dart）
create or replace function public.battle_season_info() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'season', battle_season(),
    'slot', t.season_slot,
    'theme_key', t.theme_key,
    'title', t.title_zh,
    'exam_target', t.exam_target,
    'description', t.description_zh,
    'badge_name', t.badge_name,
    'theme_enabled', t.enabled,
    'first_day', battle_season_first(battle_season()),
    'last_day', battle_season_last(battle_season()))
  from public.battle_active_theme() t
  where extract(year from battle_local())::int >= 2027
$$;
revoke all on function public.battle_season_info() from public;
grant execute on function public.battle_season_info() to anon, authenticated, service_role;

-- 出題（取代 07_排位賽.sql 的版本）：等級往主題的範圍靠，其中一部分抽考試字
create or replace function public.battle_make_round(p_match uuid, p_n int, p_lv int) returns void
language plpgsql security definer set search_path = public as $$
declare
  w     public.juango_battle_words;
  wrong public.juango_battle_words[];
  to_zh boolean := random() < 0.5;
  opts  text[];
  right_text text;
  th    public.juango_battle_season_themes;
  eff_lv int := p_lv;
  use_theme boolean := false;
begin
  th := public.battle_active_theme();
  if th.theme_key is not null then
    eff_lv := least(6, greatest(1,
      round((1 - th.lv_blend) * p_lv + th.lv_blend * (th.lv_min + th.lv_max) / 2.0)::int));
    use_theme := th.exam_tag is not null and random() < th.exam_share;
  end if;
  if use_theme then
    select b.* into w from juango_battle_words b
    join juango_battle_word_tags t on t.term = b.term and t.tag = th.exam_tag
    where b.lv = eff_lv
      and not exists (select 1 from juango_battle_rounds r where r.match_id = p_match and r.term = b.term)
    order by -ln(greatest(random(), 1e-9)) / greatest(coalesce(t.weight, 1), 0.01)
    limit 1;
  end if;
  if w.term is null then
    select * into w from juango_battle_words b
    where b.lv = eff_lv
      and not exists (select 1 from juango_battle_rounds r where r.match_id = p_match and r.term = b.term)
    order by random() limit 1;
  end if;
  if w.term is null then
    select * into w from juango_battle_words b
    where b.lv = p_lv
      and not exists (select 1 from juango_battle_rounds r where r.match_id = p_match and r.term = b.term)
    order by random() limit 1;
  end if;
  if w.term is null then raise exception '題庫還沒匯入'; end if;
  select array_agg(x) into wrong from (
    select d from (
      select distinct on (c.zh) c as d, c.pos = w.pos as same, random() as k
      from juango_battle_words c
      where c.lv = w.lv and c.term <> w.term and lower(c.term) <> lower(w.term)
        and not battle_clash(w.meanings, c.meanings, w.zh, c.zh)
      order by c.zh, random()
    ) s order by same desc, k limit 3
  ) t(x);
  if coalesce(array_length(wrong, 1), 0) < 3 then raise exception '題庫不足'; end if;
  right_text := case when to_zh then w.zh else w.term end;
  select array_agg(o order by random()) into opts from unnest(
    array[right_text] || array(select case when to_zh then (e).zh else (e).term end from unnest(wrong) e)
  ) o;
  insert into juango_battle_rounds (match_id, n, term, zh, to_zh, prompt, options, answer)
  values (p_match, p_n, w.term, w.zh, to_zh, case when to_zh then w.term else w.zh end, opts,
          array_position(opts, right_text) - 1);
end $$;
revoke all on function public.battle_make_round(uuid, int, int) from public, anon, authenticated;
grant execute on function public.battle_make_round(uuid, int, int) to service_role;

-- 賽季結算（取代 07_排位賽.sql 的版本）：那一季的主題開著時，徽章名稱前面加上主題
create or replace function public.battle_season_reset(p_season text default null) returns void
language plpgsql security definer set search_path = public as $$
declare
  s    text := coalesce(p_season, battle_season());
  nxt  text := battle_season((battle_season_last(s) + 1)::timestamp at time zone 'Asia/Taipei' + interval '12 hours');
  th   public.juango_battle_season_themes;
begin
  if split_part(s, '-S', 1)::int >= 2027 then
    select * into th from public.juango_battle_season_themes
    where season_slot = split_part(s, '-S', 2)::int and enabled;
  end if;
  insert into juango_battle_badges (user_id, season, tier, name)
  select user_id, s, (battle_tier_info(peak_rating)->>'index')::int,
         case when th.badge_name is not null
              then th.badge_name || '・' || (battle_tier_info(peak_rating)->>'name')
              else battle_tier_info(peak_rating)->>'name' end
  from juango_battle_ratings where season = s and games > 0
  on conflict do nothing;
  insert into juango_battle_ratings (user_id, season, rating, start_rating, peak_rating, rookie_done)
  select user_id, nxt, x, x, x, true from (
    select user_id, (battle_rules()->'start_rating'->>(least(6, battle_tier(rating)) - 1))::int as x
    from juango_battle_ratings where season = s and games > 0) r
  on conflict do nothing;
end $$;
revoke all on function public.battle_season_reset(text) from public, anon, authenticated;
grant execute on function public.battle_season_reset(text) to service_role;
