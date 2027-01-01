-- 對戰出題優先挑兩位玩家都沒看過（或看得最少次）的字；主題字權重只在看過次數相同的字之間作用。
-- 賽季主題的資料表和 battle_active_theme() 目前只在正式庫，repo 沒有 SQL；重跑 07 會蓋掉主題版，之後要再跑一次本檔。
-- 其餘邏輯照正式庫原樣（主題混合等級）。
create or replace function public.battle_make_round(p_match uuid, p_n integer, p_lv integer)
returns void
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  w     public.juango_battle_words;
  wrong public.juango_battle_words[];
  to_zh boolean := random() < 0.5;
  opts  text[];
  right_text text;
  th    public.juango_battle_season_themes;
  eff_lv int := p_lv;
  use_theme boolean := false;
  seen jsonb; -- 這兩位玩家以前對戰出過的字 → 次數
begin
  select coalesce(jsonb_object_agg(s.term, s.c), '{}') into seen from (
    select r.term, count(*) as c
    from juango_battle_matches me
    join juango_battle_matches m on m.id <> me.id and (m.p1 in (me.p1, me.p2) or m.p2 in (me.p1, me.p2))
    join juango_battle_rounds r on r.match_id = m.id
    where me.id = p_match
    group by r.term
  ) s;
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
    order by coalesce((seen->>b.term)::int, 0), -ln(greatest(random(), 1e-9)) / greatest(coalesce(t.weight, 1), 0.01)
    limit 1;
  end if;
  if w.term is null then
    select * into w from juango_battle_words b
    where b.lv = eff_lv
    and not exists (select 1 from juango_battle_rounds r where r.match_id = p_match and r.term = b.term)
    order by coalesce((seen->>b.term)::int, 0), random() limit 1;
  end if;
  if w.term is null then
    select * into w from juango_battle_words b
    where b.lv = p_lv
    and not exists (select 1 from juango_battle_rounds r where r.match_id = p_match and r.term = b.term)
    order by coalesce((seen->>b.term)::int, 0), random() limit 1;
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
end
$$;
revoke all on function public.battle_make_round(uuid, integer, integer) from public, anon, authenticated;
