-- 字庫戰爭：免費版每天開 1 局，Pro 不限。在 07、12 之後於 SQL Editor 執行，可重跑。
-- 只記次數；對局本身存在手機上。日期照台灣時間。
create table if not exists public.juango_wordwar_plays (
  user_id uuid not null references auth.users on delete cascade,
  day     date not null,
  plays   int  not null default 0,
  primary key (user_id, day)
);
alter table public.juango_wordwar_plays enable row level security;   -- 沒有 policy：只能透過下面的函式

-- 開新局前呼叫：{ok, left}。left 是 null 代表不限；ok=false 代表今天的免費場次用完
create or replace function public.wordwar_start() returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  me    uuid := auth.uid();
  today date := (now() at time zone 'Asia/Taipei')::date;
  n     int;
begin
  -- 2026-12-25 00:00（台灣）停止服務。要用錯誤擋：回 ok=false 的話，舊版 App 會跳付費頁
  if now() >= timestamptz '2026-12-25 00:00+08' then raise exception '字庫戰爭已停止服務'; end if;
  if me is null then raise exception '請先登入'; end if;
  if has_pro(me) or exists (select 1 from juango_battle_unlimited u where u.user_id = me and not u.paused) then
    return jsonb_build_object('ok', true, 'left', null);
  end if;
  -- 一句完成檢查加計次，同時按兩次也不會多拿
  insert into juango_wordwar_plays as p (user_id, day, plays) values (me, today, 1)
    on conflict (user_id, day) do update set plays = p.plays + 1 where p.plays < 1
    returning p.plays into n;
  return jsonb_build_object('ok', n is not null, 'left', 0);
end $$;

revoke all on function public.wordwar_start() from public, anon;
grant execute on function public.wordwar_start() to authenticated;
