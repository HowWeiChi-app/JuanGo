-- 資料庫整理和中文閱讀用的檢視表。在 SQL Editor 執行整個檔案；重跑沒關係。
--
-- 1. 刪掉沒在用的東西：一次性下載連結（dev_links、dev_link_new、dev_link_use，改用 GitHub Releases
--    和 App 內更新）、沒人呼叫的函式（ai_left、battle_room_invited）、超過一天的對戰邀請。
-- 2. 「管理」schema：欄位都是中文的檢視表，一眼看出是誰。只給 Supabase 後台（postgres）看，
--    App 和網站的 API 讀不到（不在 API 開放的 schema 裡，也收回了權限）。
--    在 Table Editor 左上角的 schema 選單選「管理」就看得到。
-- 3. 每張表和欄位的中文說明（Table Editor 的欄位說明會顯示）。
-- 4. 省空間：每天清一次舊資料（cloud_cleanup）。
--
-- 實際的表和欄位名稱還是英文：App 是照這些名稱讀寫的，改名 App 就會壞。

-- 4. 每天 04:41 清舊資料。對戰的作答明細（juango_battle_rounds）佔最多空間，但伺服器只用最近的作答
--    （電腦玩家的強度看每級最近 300 題、每人最近 5 題），所以結束超過 60 天的對戰只留比分，
--    作答明細刪掉，最新的 3000 題一定保留。過期的邀請和沒人在等的配對也清掉。
create or replace function public.cloud_cleanup() returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from juango_battle_rounds r using juango_battle_matches m
   where m.id = r.match_id and m.finished_at < now() - interval '60 days'
     and (r.match_id, r.n) not in (select match_id, n from juango_battle_rounds order by closed_at desc nulls last limit 3000);
  delete from juango_battle_invites where created_at < now() - interval '1 day';
  delete from juango_battle_queue where last_seen < now() - interval '1 hour';
  -- 異動紀錄（14_異動紀錄.sql）留 30 天
  if to_regclass('管理.audit_log') is not null then
    execute 'delete from 管理.audit_log where at < now() - interval ''30 days''';
  end if;
  -- 排程執行紀錄留 7 天（每分鐘的排程一天就幾千列，不清會一直長）
  delete from cron.job_run_details where start_time < now() - interval '7 days';
end $$;
revoke all on function public.cloud_cleanup() from public, anon, authenticated;
select cron.unschedule('cloud-cleanup') where exists (select 1 from cron.job where jobname = 'cloud-cleanup');
select cron.schedule('cloud-cleanup', '41 20 * * *', 'select public.cloud_cleanup()');

-- ------------------------------------------------------------------ 2. 中文檢視表
create schema if not exists 管理;
revoke all on schema 管理 from public;  -- 表和檢視表另外對 anon、authenticated 收回；usage 留給 14_異動紀錄.sql 的紀錄函式

create or replace view 管理.使用者 as
select upper(p.pid)                                  as "ID",
       u.email                                       as "Email",
       p.name                                        as "暱稱",
       t.note                                        as "內測名稱",
       (t.user_id is not null)                       as "開發帳號",
       case when public.gos_pro_expires_at(u.id) is not null then 'GOs PRO'
            when public.juango_pro_expires_at(u.id) is not null then '捲字 Pro' end as "Pro",
       greatest(public.gos_pro_expires_at(u.id), public.juango_pro_expires_at(u.id)) as "Pro 到期",
       p.placed_level                                as "程度測驗",
       r.rating                                      as "本季積分",
       r.games                                       as "本季場數",
       (bu.user_id is not null)                      as "對戰不限場",
       b.updated_at                                  as "最後備份",
       u.last_sign_in_at                             as "最後登入",
       u.created_at                                  as "註冊時間",
       u.id                                          as "user_id"
from auth.users u
left join public.juango_battle_players p   on p.user_id = u.id
left join public.juango_dev_testers t      on t.user_id = u.id
left join public.juango_battle_unlimited bu on bu.user_id = u.id
left join public.juango_user_backups b     on b.user_id = u.id
left join public.juango_battle_ratings r   on r.user_id = u.id and r.season = public.battle_season()
order by u.created_at;

create or replace view 管理.對戰紀錄 as
select m.created_at                                  as "開始時間",
       m.season                                      as "賽季",
       case when m.rated then '排位' else '房間' end  as "類型",
       coalesce(a.name, '?')                         as "玩家一",
       coalesce(b.name, m.bot_name, '?')             as "玩家二",
       m.p1_score                                    as "玩家一分數",
       m.p2_score                                    as "玩家二分數",
       case when m.winner is null then '平手或未結束'
            when m.winner = m.p1 then a.name else coalesce(b.name, m.bot_name) end as "勝者",
       m.p1_delta                                    as "玩家一積分變化",
       m.p2_delta                                    as "玩家二積分變化",
       m.status                                      as "狀態",
       m.reason                                      as "結束原因",
       m.code                                        as "房間代碼",
       m.id                                          as "match_id"
from public.juango_battle_matches m
left join public.juango_battle_players a on a.user_id = m.p1
left join public.juango_battle_players b on b.user_id = m.p2
order by m.created_at desc;

create or replace view 管理.單字回報 as
select w.created_at as "時間", upper(p.pid) as "ID", p.name as "暱稱", w.word as "單字", w.kind as "類型",
       w.note as "說明", w.status as "狀態", w.platform as "平台", w.app_version as "App 版本", w.id as "id"
from public.juango_word_reports w left join public.juango_battle_players p on p.user_id = w.user_id
order by w.created_at desc;

create or replace view 管理.問題回報 as
select d.created_at as "時間", upper(p.pid) as "ID", p.name as "暱稱", d.platform as "平台",
       d.version as "版本", d.build as "Build", d.device as "裝置", d.message as "說明", d.id as "id"
from public.juango_dev_reports d left join public.juango_battle_players p on p.user_id = d.user_id
order by d.created_at desc;

create or replace view 管理.方案 as
select upper(p.pid) as "ID", u.email as "Email", p.name as "暱稱", e.entitlement as "方案", e.source as "來源",
       e.status as "狀態", e.expires_at as "到期", e.updated_at as "更新時間"
from public.entitlements e join auth.users u on u.id = e.user_id left join public.juango_battle_players p on p.user_id = e.user_id
order by e.updated_at desc;

create or replace view 管理.課文書架 as
select upper(p.pid) as "ID", p.name as "暱稱", bk.title as "書名", bk.subject as "科目",
       (select count(*) from public.juango_lessons l where l.book_id = bk.id and l.deleted_at is null) as "課數",
       bk.updated_at as "更新時間", bk.deleted_at as "刪除時間"
from public.juango_books bk left join public.juango_battle_players p on p.user_id = bk.user_id
order by bk.updated_at desc;

grant usage on schema 管理 to postgres;
revoke all on all tables in schema 管理 from public, anon, authenticated;
