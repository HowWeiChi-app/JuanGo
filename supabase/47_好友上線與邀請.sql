-- 好友上線狀態、好友列表，以及邀請好友對戰（誰在線上、邀請進行到哪裡、可以再邀請）。
-- 要在 08_對戰社交.sql、09_房間等候室.sql 之後，可以重跑。重跑 07 之後要再跑一次 16_對戰權限.sql。
-- 舊版 App 也能用：原本的函式只多欄位，回傳的樣子不變。

-- App 在前景時每 2 秒會問一次有沒有邀請，順便記下「這個人還在」；最多 10 秒寫一次，不留歷史
create table if not exists public.juango_online (
  user_id uuid primary key references auth.users on delete cascade,
  seen_at timestamptz not null default now()
);
alter table public.juango_online enable row level security;
revoke all on public.juango_online from public, anon, authenticated;
comment on table public.juango_online is '[捲字] 最後一次開著 App 的時間（只記最新一次），用來判斷好友在不在線上';

-- sent 等待回覆、seen 對方看到了、declined 拒絕、accepted 接受
alter table public.juango_battle_invites add column if not exists status text not null default 'sent';
alter table public.juango_battle_invites drop constraint if exists juango_battle_invites_status_check;
alter table public.juango_battle_invites add constraint juango_battle_invites_status_check
  check (status in ('sent', 'seen', 'declined', 'accepted'));

-- playing 正在對戰或在房間裡、online 開著 App、offline 不在。30 秒沒消息算離線
create or replace function public.battle_presence(p_user uuid) returns text
language sql stable security definer set search_path = public as $$
  select case
    when exists (select 1 from juango_battle_matches m
                 where m.status <> 'finished'
                   and ((m.p1 = p_user and m.p1_seen >= clock_timestamp() - interval '15 seconds')
                     or (m.p2 = p_user and m.p2_seen >= clock_timestamp() - interval '15 seconds'))) then 'playing'
    when exists (select 1 from juango_online o
                 where o.user_id = p_user and o.seen_at >= clock_timestamp() - interval '30 seconds') then 'online'
    else 'offline' end
$$;

-- 好友列表；room 是好友現在開著、還在等人的房間代碼（可以一鍵加入），沒有就是 null；status 見 battle_presence
create or replace function public.battle_friend_list() returns jsonb
language sql security definer set search_path = public as $$
  select coalesce(jsonb_agg(x order by (x->>'room') is null, x->>'status' = 'offline', x->>'name'), '[]'::jsonb) from (
    select battle_side(f.friend_id, null, null, 0, auth.uid()) || jsonb_build_object(
      'status', battle_presence(f.friend_id),
      'room', (
        select m.code from juango_battle_matches m
        where m.p1 = f.friend_id and m.status = 'waiting' and m.code is not null and m.p2 is null
          and m.p1_seen >= clock_timestamp() - interval '15 seconds'
        order by m.created_at desc limit 1)) as x
    from juango_battle_friends f
    where f.user_id = auth.uid() and not battle_blocked_between(f.user_id, f.friend_id)
  ) s
$$;

-- 房主邀請好友（p_pid 是好友代碼／pid）。對方在線上、沒在對戰才能邀請；被拒絕或沒回應可以再邀請
create or replace function public.battle_room_invite(p_match uuid, p_pid text) returns void
language plpgsql security definer set search_path = public as $$
declare
  me  uuid := auth.uid();
  who uuid;
begin
  if not exists (select 1 from juango_battle_matches where id = p_match and p1 = me and status = 'waiting' and code is not null) then
    raise exception '找不到這個房間';
  end if;
  select user_id into who from juango_battle_players where pid = lower(trim(coalesce(p_pid, '')));
  if who is null or not exists (select 1 from juango_battle_friends where user_id = me and friend_id = who) then
    raise exception '只能邀請好友';
  end if;
  if battle_blocked_between(me, who) then raise exception '無法邀請'; end if;
  case battle_presence(who)
    when 'offline' then raise exception '好友目前不在線上，無法邀請';
    when 'playing' then raise exception '好友正在對戰，請稍後再邀請';
    else null;
  end case;
  insert into juango_battle_invites (match_id, from_user, to_user) values (p_match, me, who)
  on conflict (match_id, to_user) do update set created_at = now(), status = 'sent'
    -- 連點不會一直跳：對方還沒回覆時，5 秒內再按不算
    where juango_battle_invites.status in ('declined', 'accepted') or juango_battle_invites.created_at < now() - interval '5 seconds';
end $$;

-- 收到的邀請：還沒看過、房間還開著、房主 15 秒內還在、還沒有房客、10 分鐘內的邀請。順便記下我在線上
create or replace function public.battle_my_invites() returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return '[]'::jsonb; end if;
  insert into juango_online (user_id, seen_at) values (auth.uid(), clock_timestamp())
  on conflict (user_id) do update set seen_at = excluded.seen_at
    where juango_online.seen_at < clock_timestamp() - interval '10 seconds';
  return (
    select coalesce(jsonb_agg(x order by x->>'at' desc), '[]'::jsonb) from (
      select battle_side(i.from_user, null, null, 0, auth.uid())
             || jsonb_build_object('id', i.id, 'code', m.code, 'at', i.created_at) as x
      from juango_battle_invites i join juango_battle_matches m on m.id = i.match_id
      where i.to_user = auth.uid() and i.status = 'sent' and i.created_at >= now() - interval '10 minutes'
        and m.status = 'waiting' and m.code is not null and m.p2 is null and m.bot_rating is null
        and m.p1_seen >= clock_timestamp() - interval '15 seconds'
        and not battle_blocked_between(i.from_user, i.to_user)
      order by i.created_at desc limit 5
    ) s);
end $$;

-- 邀請跳出來了（同一次邀請只跳一次）。以前是刪掉那一列，邀請的人就不知道對方看到了沒
create or replace function public.battle_invite_dismiss(p_id bigint) returns void
language sql security definer set search_path = public as $$
  update juango_battle_invites set status = 'seen' where id = p_id and to_user = auth.uid() and status = 'sent'
$$;

create or replace function public.battle_invite_answer(p_id bigint, p_accept boolean) returns void
language sql security definer set search_path = public as $$
  update juango_battle_invites set status = case when p_accept then 'accepted' else 'declined' end
  where id = p_id and to_user = auth.uid()
$$;

-- 舊版 App：房主邀請過誰（好友代碼的陣列）。拒絕的不列，才能再邀請
create or replace function public.battle_room_invited(p_match uuid) returns jsonb
language sql security definer set search_path = public as $$
  select coalesce(jsonb_agg(p.pid), '[]'::jsonb)
  from juango_battle_invites i join juango_battle_players p on p.user_id = i.to_user
  where i.match_id = p_match and i.from_user = auth.uid() and i.status <> 'declined'
$$;

-- 房主看每個邀請進行到哪裡：[{pid, status}]
create or replace function public.battle_room_invites(p_match uuid) returns jsonb
language sql security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('pid', p.pid, 'status', i.status)), '[]'::jsonb)
  from juango_battle_invites i join juango_battle_players p on p.user_id = i.to_user
  where i.match_id = p_match and i.from_user = auth.uid()
$$;

revoke all on function public.battle_presence(uuid) from public, anon, authenticated;
revoke all on function public.battle_friend_list(), public.battle_room_invite(uuid, text), public.battle_my_invites(),
  public.battle_invite_dismiss(bigint), public.battle_invite_answer(bigint, boolean), public.battle_room_invited(uuid),
  public.battle_room_invites(uuid) from public, anon;
grant execute on function public.battle_friend_list(), public.battle_room_invite(uuid, text), public.battle_my_invites(),
  public.battle_invite_dismiss(bigint), public.battle_invite_answer(bigint, boolean), public.battle_room_invited(uuid),
  public.battle_room_invites(uuid) to authenticated;
