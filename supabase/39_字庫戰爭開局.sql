-- 字庫戰爭開局：兩台裝置同時開始只會有一局（和單字對戰一樣，有進行中的就接回那一局）。可重跑。
-- 需要 35（場次）和 38（同步表）。回傳 {ok, resumed, run}：
--   ok=false 今天的免費場次用完；resumed=true 帳號上已有這一季進行中的局，run 是那一局（不扣場次）
create or replace function public.wordwar_open(p_season text, p_run jsonb, p_run_at bigint, p_platform text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  me  uuid := auth.uid();
  cur public.juango_wordwar_sync%rowtype;
begin
  -- 停止服務後，進行中的局也不能接回來（日期和 35 的 wordwar_start 要一樣）
  if now() >= timestamptz '2026-12-25 00:00+08' then raise exception '字庫戰爭已停止服務'; end if;
  if me is null then raise exception '請先登入'; end if;
  if jsonb_typeof(p_run) is distinct from 'object' or length(p_run::text) > 200000 then raise exception '資料格式不對'; end if;
  insert into juango_wordwar_sync (user_id) values (me) on conflict do nothing;
  -- 鎖住這一列：同時開局的第二台會等第一台寫完，然後看到進行中的局
  select * into cur from juango_wordwar_sync where user_id = me for update;
  if cur.season = p_season and jsonb_typeof(cur.run) = 'object' and cur.run ->> 'cleared' is null then
    return jsonb_build_object('ok', true, 'resumed', true, 'run', cur.run, 'run_at', cur.run_at);
  end if;
  if not (wordwar_start() ->> 'ok')::boolean then return jsonb_build_object('ok', false); end if;
  update juango_wordwar_sync
     set season = greatest(season, p_season), progress = case when season < p_season then 0 else progress end,
         run = p_run, run_at = p_run_at, platform = coalesce(p_platform, ''), updated_at = now()
   where user_id = me;
  return jsonb_build_object('ok', true, 'resumed', false);
end $$;

revoke all on function public.wordwar_open(text, jsonb, bigint, text) from public, anon;
grant execute on function public.wordwar_open(text, jsonb, bigint, text) to authenticated;
