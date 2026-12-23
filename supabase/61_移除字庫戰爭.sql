-- 字庫戰爭 2026-12-25 停止服務後，把它留在資料庫裡的東西清掉（要先重跑 57_監控後台.sql，
-- 後台總覽才不會去讀已經刪掉的表）。刪掉的通關進度、排行和場次紀錄拿不回來。可以重跑。
do $$
declare f record;
begin
  if now() < timestamptz '2026-12-25 00:00+08' then
    raise exception '字庫戰爭 2026-12-25 才停止服務，現在不能刪';
  end if;
  for f in select p.oid::regprocedure sig from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and (p.proname like 'wordwar\_%'
             or p.proname = 'juango_admin_stats') loop   -- 舊的開發者總覽，沒人呼叫、會讀場次表
    execute 'drop function ' || f.sig;
  end loop;
end $$;
drop table if exists public.juango_wordwar_sync, public.juango_wordwar_ranks,
  public.juango_wordwar_plays, public.juango_wordwar_pack;
