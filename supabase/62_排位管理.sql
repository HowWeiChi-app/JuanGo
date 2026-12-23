-- 排位管理：改名每週最多 3 次、後台直接封／解封排位賽（被暫停的人會收到推播）、後台看得到用過的名稱。
-- 要在 07、15、41、46 之後執行；重跑沒關係。
-- 改名次數的限制寫在 07 的 battle_set_name。

alter table public.juango_battle_players add column if not exists name_week date;                      -- 這個計數是哪一週（週一，台北時間）
alter table public.juango_battle_players add column if not exists name_changes int not null default 0;
alter table public.juango_battle_players add column if not exists ranked_lock_reason text;             -- 後台封的原因；空的是系統偵測到外掛
alter table public.juango_battle_players add column if not exists ranked_locked_at timestamptz;
alter table public.juango_battle_players add column if not exists ranked_unlocked_at timestamptz;      -- 解除之前的外掛紀錄不再算

-- App 看到的暫停原因
create or replace function public.battle_lock_text(p_reason text) returns text
language sql immutable as $$
  select case when p_reason is null then '系統偵測到疑似外掛。如果是誤判，請聯絡開發者'
              else p_reason || '。如有疑問請聯絡開發者' end
$$;
revoke all on function public.battle_lock_text(text) from public, anon, authenticated;

-- 不管是後台、外掛偵測還是在 SQL Editor 改 ranked_locked，都從這裡記時間和發通知。
-- 通知只發給這個人（target_user，46_推播公告.sql），內容固定：原因不放在鎖定畫面上
create or replace function public.battle_rank_lock_changed() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.ranked_locked and not old.ranked_locked then
    new.ranked_locked_at := now();
    insert into juango_announcements (title, body, audience, target_user)
    values ('排位賽已暫停', '您的帳號暫時不能進行排位賽，房間對戰照常。如有疑問請聯絡開發者。', 'all', new.user_id);
  elsif old.ranked_locked and not new.ranked_locked then
    new.ranked_unlocked_at := now();
    new.ranked_lock_reason := null;
    delete from juango_announcements where target_user = new.user_id and sent_at is null;   -- 還沒送出的不用送了
  end if;
  return new;
end $$;
revoke all on function public.battle_rank_lock_changed() from public, anon, authenticated;

drop trigger if exists rank_lock on public.juango_battle_players;
create trigger rank_lock before update of ranked_locked on public.juango_battle_players
  for each row execute function public.battle_rank_lock_changed();

-- 後台（beta-admin）用：p_pid 是後台看到的使用者 ID。回 'ok' 或 'not_found'
create or replace function public.admin_rank_lock(p_pid text, p_lock boolean, p_reason text default null) returns text
language plpgsql security definer set search_path = public as $$
declare u uuid;
begin
  update juango_battle_players
     set ranked_locked = p_lock,
         ranked_lock_reason = case when p_lock then coalesce(nullif(rtrim(btrim(p_reason), '。. '), ''), '開發者暫停了您的排位賽') end
   where pid = lower(p_pid)
  returning user_id into u;
  if u is null then return 'not_found'; end if;
  if p_lock then delete from juango_battle_queue where user_id = u; end if;   -- 正在配對的也配不到
  return 'ok';
end $$;
revoke all on function public.admin_rank_lock(text, boolean, text) from public, anon, authenticated;
grant execute on function public.admin_rank_lock(text, boolean, text) to service_role;

-- 用過的名稱。只有後台看得到（57 的 juango_monitor_players），其他玩家看不到
create table if not exists public.juango_battle_name_history (
  user_id uuid not null references auth.users (id) on delete cascade,
  name    text not null,
  until   timestamptz not null default now(),   -- 最後一次換掉它的時間
  primary key (user_id, name)
);
alter table public.juango_battle_name_history enable row level security;
revoke all on public.juango_battle_name_history from anon, authenticated;

create or replace function public.battle_name_changed() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into juango_battle_name_history (user_id, name) values (old.user_id, old.name)
  on conflict (user_id, name) do update set until = now();
  return new;
end $$;
revoke all on function public.battle_name_changed() from public, anon, authenticated;

drop trigger if exists name_history on public.juango_battle_players;
create trigger name_history after update of name on public.juango_battle_players
  for each row when (new.name is distinct from old.name) execute function public.battle_name_changed();

-- 裝上之前改掉的名稱：快照（44_快照.sql）還留著的那幾天補得回來
do $$
begin
  if to_regclass('快照.資料') is null then return; end if;
  insert into public.juango_battle_name_history (user_id, name, until)
  select p.user_id, s.data->>'name', max(s.taken_on)
    from 快照.資料 s join public.juango_battle_players p on p.user_id = (s.data->>'user_id')::uuid
   where s.tbl = 'public.juango_battle_players' and s.data->>'name' <> p.name
   group by 1, 2
  on conflict do nothing;
end $$;
