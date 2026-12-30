-- 單字對戰的賽季排行榜：真人優先，不足 leaderboard.top（20）人時用電腦補滿；電腦只取 1200 分以上，優先從最低與最高真人分數之間挑（不夠才取最接近的），插在真人之間。
-- 字庫戰爭的排行榜、電腦互打、配對、積分、段位分布都不受這個檔影響。
-- 要在 34 之後執行，可重跑；重跑 08 或 34 之後要再跑一次這個檔。
do $do$
declare
  d    text;
  base text := 'from battle_season_pool(p_season, p_min) p';
  fill text := $sql$from (
      select * from battle_season_pool(p_season, p_min) h where h.bot is null
      union all
      (select * from battle_season_pool(p_season, p_min) b where b.bot is not null and b.rating >= 1200
       order by greatest((select min(rating) from battle_season_pool(p_season, p_min) m where m.bot is null) - b.rating,
                         b.rating - (select max(rating) from battle_season_pool(p_season, p_min) m where m.bot is null), 0),
                md5(b.bot || p_season)
       limit greatest(0, (battle_rules()->'leaderboard'->>'top')::int
                         - (select count(*) from battle_season_pool(p_season, p_min) c where c.bot is null)))
    ) p$sql$;
begin
  d := pg_get_functiondef('public.battle_board_season(text, int, uuid)'::regprocedure);
  if d like '%md5(b.bot || p_season)%' then return; end if;
  if d like '%' || base || ' where p.bot is null%' then
    execute replace(d, base || ' where p.bot is null', fill);
  elsif d like '%' || base || '%' then
    execute replace(d, base, fill);
  else
    raise exception 'battle_board_season 的內容與預期不同';
  end if;
end $do$;
