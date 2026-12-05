-- 電腦玩家 200 台（都不是預設名字）、只有 3 台實力在 1800 以上、部分在排行榜匿名；單字對戰照段位出題。
-- 在 08_對戰社交.sql 之後執行，可以重複執行。重跑 07／08 會換回舊版，要接著重跑這個檔。

create or replace function public.battle_bot_names() returns text[]
language sql immutable set search_path = public as $$
  select array[
    'nick_h','阿翔','小米','熱可可','海苔飯糰','晚點再讀','咚咚','joanne.l','kyle0719','芋頭牛奶',
    '睡前十題','Hank.W','米米','週末補眠','pudding_','烤布蕾','kevin0812','amy_chen','jason.lin','ethan_wu',
    'chloe1103','ian_huang','vivi_0920','leo.tsai','grace_lai','ryan27','annie.c','max_0505','yuki_tw','eric0716',
    'joyce.h','wendy_yang','alan1029','iris_ko','daniel.lee','sandy0313','yuchen_','tingyu0228','weiting.c','hsuan_0619',
    'pinyu_','yihsuan1107','chiahao_tw','tzuyu.w','po_han','shihyu0901','柚子茶加冰','一條鹹魚','肥宅快樂水','香菜退散',
    '吐司邊','黑糖珍奶','雞排加辣','蘿蔔糕','小籠包控','綠茶無糖','今天吃什麼','窩不知道','數學好難QQ','壞掉的鬧鐘',
    '安安你好','啾咪','起司貓','阿嬤的芭樂','林小柚','陳品妤','王小捲','蕭蕭','歐陽','品品',
    'Ting','Yi','yu._.','chen','莓果優格','芒果冰','咖哩飯','鹽酥雞','豬豬','好想吃火鍋',
    '隔壁的阿明','早餐店奶茶','卷卷','睡不飽','想放假','不想早起','珍奶續命','早八戰士','三分鐘熱度','讀書好累',
    '一直想睡','今天也很累','肚子餓了','zzz','hihi','嗯嗯','好喔','qq','路過','隨便啦',
    'ray.chang','mandy_lin','kai0924','sophia.w','jay_hsu','olivia0305','tim.huang','bella_c','howard11','nina.yeh',
    'oscar_tw','cindy0817','aaron.liu','peggy_su','louis0129','emma.kuo','benny_77','rachel.t','vincent0611','ivy_chou',
    'sam.wu','jolin_0402','marcus.c','tiffany_h','andy1225','zoey.lai','frank_peng','hannah0708','kenny.yang','lulu_0213',
    'yenting_','chunwei.l','peiyu0516','guanyu_tw','shuhan.c','bohan0922','yuting.h','chengen_','jiawei0307','mingzhe.w',
    '鮭魚飯糰','半糖少冰','宵夜不能停','鬧鐘響三次','期末求過','單字背不完','圖書館常客','補習班逃兵','熬夜冠軍','段考地獄',
    '英文苦手','滿分預定','學測倒數中','指考戰士','筆記借我抄','螢光筆用完','立可帶沒了','福利社排隊','午休不睡覺','放學衝第一',
    '麻辣鴨血','地瓜球','蔥抓餅加蛋','滷肉飯大碗','仙草凍','抹茶拿鐵','布丁狗派','章魚燒','鳳梨酥','杏仁豆腐',
    '阿哲','小安','宥勳','子晴','柏翰','詠晴','承恩','語彤','冠廷','欣妤',
    'Leo','Mia','Jason','Zoe','Eric','momo_','neko77','sunny.','haha88','okok_',
    '鯊魚抱枕','雨天不想出門','便利商店常客','晚安世界','差一分及格','橘子汽水','週五萬歲','yoyo_','kiki.w','阿凱']
$$;

alter table public.juango_battle_bot_ratings add column if not exists hide_board boolean not null default false;  -- 排行榜顯示匿名玩家

-- 這季還沒有的電腦補進來。實力隨機抽（和名字無關）：3 台 1880～1920、約四分之一 1400～1600、其他 850～1399；
-- 起始積分＝實力（互打是零和，從低分起步爬不上去）；約三成在排行榜匿名
create or replace function public.battle_bot_seed(p_season text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if (select count(*) from juango_battle_bot_ratings where season = p_season and name = any(battle_bot_names()) and strength is not null)
     >= cardinality(battle_bot_names()) then return; end if;
  insert into juango_battle_bot_ratings (season, name, rating, peak_rating, strength, hide_board)
  select p_season, n, s, s, s, random() < 0.3 from (
    select n, case when j <= 3 then 1880 + floor(random() * 41)
                   when j <= 50 then 1400 + floor(random() * 201)
                   else 850 + floor(random() * 550) end::int as s
    from (select n, row_number() over (order by random()) as j from unnest(battle_bot_names()) n) x) y
  on conflict (season, name) do nothing;
end $$;
revoke all on function public.battle_bot_seed(text) from public, anon, authenticated;

-- 出題的單字等級＝段位：尊貴鉑金第 1 級 … 傳奇卷神第 6 級（雙方平均積分）
create or replace function public.battle_word_level(avg_rating numeric) returns int
language sql stable set search_path = public as $$
  select least(6, greatest(1, battle_tier(round(avg_rating)::int)))
$$;

create or replace function public.battle_board_season(p_season text, p_min int, p_viewer uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  top  jsonb;
  mine jsonb;
begin
  with ranked as (
    select p.*, row_number() over (order by p.rating desc, p.peak_rating desc, coalesce(p.user_id::text, p.bot)) as place
    from battle_season_pool(p_season, p_min) p
  ), shown as (
    select r.*, coalesce(h.hide_board, false) as bot_hidden
    from ranked r left join juango_battle_bot_ratings h on h.season = p_season and h.name = r.bot
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'rank', place, 'name', case when bot_hidden then '匿名玩家' else coalesce(bot, battle_board_name(user_id, p_viewer)) end,
           'pid', case when bot_hidden then null
                       when bot is not null then battle_bot_pid(bot)
                       when battle_board_name(user_id, p_viewer) = '匿名玩家' then null
                       else (select pid from juango_battle_players where user_id = ranked_rows.user_id) end,
           'rating', rating, 'tier_name', battle_tier_info(rating)->>'name',
           'win_rate', round(wins::numeric / greatest(games, 1), 3), 'me', coalesce(user_id = p_viewer, false)) order by place)
           filter (where place <= (battle_rules()->'leaderboard'->>'top')::int), '[]'::jsonb),
         (select jsonb_build_object('rank', place, 'rating', rating, 'tier_name', battle_tier_info(rating)->>'name',
                                    'win_rate', round(wins::numeric / greatest(games, 1), 3), 'games', games)
            from shown where user_id = p_viewer)
    into top, mine
  from shown as ranked_rows;
  if mine is null then
    select jsonb_build_object('rank', null, 'rating', rating, 'tier_name', battle_tier_info(rating)->>'name',
                              'win_rate', round(wins::numeric / greatest(games, 1), 3), 'games', games)
      into mine from juango_battle_ratings where user_id = p_viewer and season = p_season and games > 0;
  end if;
  return jsonb_build_object('top', top, 'me', mine);
end $$;

-- 互打的積分固定在實力 ±80：只打分數相近的，打幾十萬場後整群會漂走（模擬最高漂到 2500 以上）
create or replace function public.battle_bot_sim(p_n int) returns int
language plpgsql security definer set search_path = public as $$
declare
  s    text := battle_season();
  minr int := (battle_rules()->>'min_rating')::int;
  a    public.juango_battle_bot_ratings;
  b    public.juango_battle_bot_ratings;
  ea   numeric;   -- 照積分差算的 a 期望得分（Elo）
  d    int;       -- a 這場加幾分（b 扣同樣的分數）
  pa   numeric;
  roll numeric;
  outa text;
  done int := 0;
begin
  if battle_phase() <> 'open' then return 0; end if;   -- 賽季結算那段時間不打
  perform battle_bot_seed(s);
  for i in 1 .. greatest(coalesce(p_n, 0), 0) loop
    select * into a from juango_battle_bot_ratings x
    where x.season = s and x.name = any(battle_bot_names())
      and not exists (select 1 from juango_battle_bot_removed r where r.name = x.name)
    order by random() limit 1;
    exit when not found;
    -- 對手：積分最接近的 6 台裡隨機一台，和排位賽配對一樣挑分數相近的
    select * into b from (
      select * from juango_battle_bot_ratings x
      where x.season = s and x.name <> a.name and x.name = any(battle_bot_names())
        and not exists (select 1 from juango_battle_bot_removed r where r.name = x.name)
      order by abs(x.rating - a.rating), random() limit 6) y
    order by random() limit 1;
    exit when not found;
    pa := 1 / (1 + power(10::numeric, (coalesce(b.strength, b.rating) - coalesce(a.strength, a.rating)) / 400.0));
    roll := random();
    outa := case when roll < 0.05 then 'draw' when roll < 0.05 + 0.95 * pa then 'win' else 'loss' end;
    ea := 1 / (1 + power(10::numeric, (b.rating - a.rating) / 400.0));
    d := round(16 * (case outa when 'win' then 1 when 'loss' then 0 else 0.5 end - ea))::int;
    update juango_battle_bot_ratings set
      rating = greatest(minr, coalesce(strength, rating) - 80, least(coalesce(strength, rating) + 80, rating + d)),
      games = games + 1, sim_games = sim_games + 1, wins = wins + (outa = 'win')::int, losses = losses + (outa = 'loss')::int, draws = draws + (outa = 'draw')::int
    where season = s and name = a.name;
    update juango_battle_bot_ratings set
      rating = greatest(minr, coalesce(strength, rating) - 80, least(coalesce(strength, rating) + 80, rating - d)),
      games = games + 1, sim_games = sim_games + 1, wins = wins + (outa = 'loss')::int, losses = losses + (outa = 'win')::int, draws = draws + (outa = 'draw')::int
    where season = s and name = b.name;
    update juango_battle_bot_ratings set peak_rating = greatest(peak_rating, rating) where season = s and name in (a.name, b.name);
    done := done + 1;
  end loop;
  return done;
end $$;

-- 互打改成全天平均：一天 20000 場（每分鐘約 14 場，每台一天約 200 場）
alter table public.juango_battle_bot_sim_days alter column target set default 20000;
alter table public.juango_battle_bot_sim_days alter column from_t set default '00:00';
alter table public.juango_battle_bot_sim_days alter column until_t set default '23:59:59';
-- 今天剩下的時間照同樣的速度打
update public.juango_battle_bot_sim_days set from_t = '00:00', until_t = '23:59:59', asap = false,
  target = played + ceil(20000 * (1 - extract(epoch from public.battle_local()::time) / 86400.0))::int
where day = public.battle_local()::date;
insert into public.juango_battle_bot_sim_days (day, target)
values (public.battle_local()::date, ceil(20000 * (1 - extract(epoch from public.battle_local()::time) / 86400.0))::int)
on conflict (day) do nothing;

-- 本賽季套用一次：這季名單上的電腦重抽（舊名單留下的列不動，本來就不上榜）
do $$ begin
  insert into public.juango_battle_bot_resets (tag) values ('roster-200-2026-12-05') on conflict do nothing;
  if found then
    delete from public.juango_battle_bot_ratings where season = public.battle_season() and name = any(public.battle_bot_names());
    perform public.battle_bot_seed(public.battle_season());
  end if;
end $$;
