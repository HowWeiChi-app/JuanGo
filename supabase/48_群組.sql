-- 群組：用群組代碼加入，一起編輯共同清單，看群組積分榜。要在 07_排位賽.sql 之後，可以重跑。
-- 共同清單一個字一列：兩個人同時加字不會互相蓋掉。只有成員讀得到，全部經過下面的函式，表不直接開放。
-- 群組不屬於某一個帳號：建立的人離開或刪帳號，由最早加入的成員接手；最後一個人離開時群組就刪除。
-- 上限：每人 10 個群組、每群 50 人、每群 30 個清單、每個清單 2000 字。

create table if not exists public.juango_groups (
  id         uuid primary key default gen_random_uuid(),
  code       text not null unique,
  name       text not null check (char_length(name) between 1 and 30),
  created_at timestamptz not null default now()
);
create table if not exists public.juango_group_members (
  group_id  uuid not null references public.juango_groups on delete cascade,
  user_id   uuid not null references auth.users on delete cascade,
  owner     boolean not null default false,
  joined_at timestamptz not null default clock_timestamp(),
  primary key (group_id, user_id)
);
create index if not exists juango_group_members_user on public.juango_group_members (user_id);
create table if not exists public.juango_group_lists (
  id         bigint generated always as identity primary key,
  group_id   uuid not null references public.juango_groups on delete cascade,
  name       text not null check (char_length(name) between 1 and 60),
  created_at timestamptz not null default now(),
  unique (group_id, name)
);
create table if not exists public.juango_group_words (
  list_id  bigint not null references public.juango_group_lists on delete cascade,
  term     text not null check (char_length(term) between 1 and 60),
  pos      text not null default '' check (char_length(pos) <= 20),
  zh       text[] not null default '{}',
  added_at timestamptz not null default clock_timestamp(),
  primary key (list_id, term)
);
comment on table public.juango_groups is '[捲字] 群組：名稱和加入用的代碼';
comment on table public.juango_group_members is '[捲字] 群組成員';
comment on table public.juango_group_lists is '[捲字] 群組的共同清單';
comment on table public.juango_group_words is '[捲字] 共同清單裡的單字（不記是誰加的）';

do $$
declare t text;
begin
  foreach t in array array['juango_groups', 'juango_group_members', 'juango_group_lists', 'juango_group_words'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
  end loop;
end $$;

-- 成員離開（或刪帳號）：沒人了就刪群組，建立的人走了就換最早加入的
create or replace function public.group_member_left() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform 1 from juango_groups where id = old.group_id for update;
  if not exists (select 1 from juango_group_members where group_id = old.group_id) then
    delete from juango_groups where id = old.group_id;
  elsif not exists (select 1 from juango_group_members where group_id = old.group_id and owner) then
    update juango_group_members set owner = true where group_id = old.group_id and user_id = (
      select user_id from juango_group_members where group_id = old.group_id order by joined_at, user_id limit 1);
  end if;
  return null;
end $$;
drop trigger if exists group_member_left on public.juango_group_members;
create trigger group_member_left after delete on public.juango_group_members
  for each row execute function public.group_member_left();

-- 不是成員就停下來（p_owner：還要是管理的人）。內部用
create or replace function public.group_check(p_group uuid, p_owner boolean default false) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception '請先登入'; end if;
  if not exists (select 1 from juango_group_members where group_id = p_group and user_id = auth.uid()) then
    raise exception '你不在這個群組裡';
  end if;
  if p_owner and not exists (select 1 from juango_group_members where group_id = p_group and user_id = auth.uid() and owner) then
    raise exception '只有群組管理者可以這樣做';
  end if;
end $$;

create or replace function public.group_of_list(p_list bigint) returns uuid
language plpgsql security definer set search_path = public as $$
declare g uuid;
begin
  select group_id into g from juango_group_lists where id = p_list;
  if g is null then raise exception '這個清單已經被刪除'; end if;
  perform group_check(g);
  return g;
end $$;

create or replace function public.group_name(p_name text, p_max int) returns text
language plpgsql stable set search_path = public as $$
declare n text := trim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g'));
begin
  if n = '' then raise exception '名稱不能空白'; end if;
  if char_length(n) > p_max then raise exception '名稱最多 % 個字', p_max; end if;
  -- 後台擋下的名稱（55_名稱掃描.sql）不能再改回來
  if exists (select 1 from juango_battle_locked_names l where lower(l.name) = lower(n)) then raise exception '這個名稱不能使用'; end if;
  return n;
end $$;

-- 我的群組：成員（含積分，App 用來排群組積分榜）和共同清單
create or replace function public.group_mine() returns jsonb
language sql security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', g.id, 'name', g.name, 'code', g.code, 'owner', mine.owner,
    'members', (select coalesce(jsonb_agg(battle_side(m.user_id, null, null, 0, auth.uid())
                  || jsonb_build_object('owner', m.owner, 'me', m.user_id = auth.uid()) order by m.joined_at), '[]'::jsonb)
                from juango_group_members m join juango_battle_players p on p.user_id = m.user_id where m.group_id = g.id),
    'lists', (select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'name', l.name,
                  'count', (select count(*) from juango_group_words w where w.list_id = l.id)) order by l.created_at, l.id), '[]'::jsonb)
              from juango_group_lists l where l.group_id = g.id)
  ) order by mine.joined_at), '[]'::jsonb)
  from juango_group_members mine join juango_groups g on g.id = mine.group_id
  where mine.user_id = auth.uid()
$$;

create or replace function public.group_enter(p_group uuid, p_owner boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform battle_player(null);  -- 第一次用社交功能的人先有名字和好友代碼
  perform pg_advisory_xact_lock(hashtext('juango_groups:' || auth.uid()::text));
  if (select count(*) from juango_group_members where user_id = auth.uid()) >= 10 then raise exception '最多加入 10 個群組'; end if;
  if (select count(*) from juango_group_members where group_id = p_group) >= 50 then raise exception '這個群組已滿 50 人'; end if;
  insert into juango_group_members (group_id, user_id, owner) values (p_group, auth.uid(), p_owner);
end $$;

create or replace function public.group_create(p_name text) returns uuid
language plpgsql security definer set search_path = public as $$
declare g uuid;
begin
  if auth.uid() is null then raise exception '請先登入'; end if;
  insert into juango_groups (code, name) values (new_share_code(), group_name(p_name, 30)) returning id into g;
  perform group_enter(g, true);
  return g;
end $$;

-- 代碼不分大小寫，中間的橫線可有可無。已經在裡面就直接回傳
create or replace function public.group_join(p_code text) returns uuid
language plpgsql security definer set search_path = public as $$
declare g uuid;
begin
  if auth.uid() is null then raise exception '請先登入'; end if;
  select id into g from juango_groups
  where code = upper(regexp_replace(coalesce(p_code, ''), '[^0-9A-Za-z]', '', 'g')) for update;
  if g is null then raise exception '找不到這個群組代碼'; end if;
  if exists (select 1 from juango_group_members where group_id = g and user_id = auth.uid()) then return g; end if;
  -- 自己封鎖了管理者：說得出原因，解除就能加。反過來（被封鎖）維持含糊的訊息
  if exists (select 1 from juango_group_members m join juango_battle_blocks b on b.blocker = auth.uid() and b.blocked = m.user_id
             where m.group_id = g and m.owner) then
    raise exception '您封鎖了這個群組的管理者，請到「排行榜與封鎖」解除後再加入';
  end if;
  if exists (select 1 from juango_group_members m where m.group_id = g and m.owner and battle_blocked_between(m.user_id, auth.uid())) then
    raise exception '無法加入這個群組';
  end if;
  perform group_enter(g, false);
  return g;
end $$;

create or replace function public.group_leave(p_group uuid) returns void
language sql security definer set search_path = public as $$
  delete from juango_group_members where group_id = p_group and user_id = auth.uid()
$$;

create or replace function public.group_rename(p_group uuid, p_name text) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform group_check(p_group, true);
  update juango_groups set name = group_name(p_name, 30) where id = p_group;
end $$;

-- 管理者請人離開；代碼一起換掉，不然對方可以馬上再加入
create or replace function public.group_kick(p_group uuid, p_pid text) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform group_check(p_group, true);
  delete from juango_group_members where group_id = p_group and user_id <> auth.uid()
    and user_id = (select user_id from juango_battle_players where pid = lower(trim(coalesce(p_pid, ''))));
  if found then update juango_groups set code = new_share_code() where id = p_group; end if;
end $$;

-- 加字：[{"w":"harbor","pos":"n.","zh":["港口"]}]。已經有的字不動，回傳真的加了幾個
create or replace function public.group_words_add(p_list bigint, p_words jsonb) returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  perform group_of_list(p_list);
  if jsonb_typeof(p_words) is distinct from 'array' or jsonb_array_length(p_words) > 2000 then raise exception '單字格式不正確'; end if;
  perform 1 from juango_group_lists where id = p_list for update;
  insert into juango_group_words (list_id, term, pos, zh)
  select p_list, t.term, left(coalesce(t.x->>'pos', ''), 20),
         coalesce((select array_agg(left(z, 60)) from (select z from jsonb_array_elements_text(
           case when jsonb_typeof(t.x->'zh') = 'array' then t.x->'zh' else '[]'::jsonb end) z where trim(z) <> '' limit 8) s), '{}')
  from (select distinct on (term) term, x from (
          select lower(trim(x->>'w')) term, x from jsonb_array_elements(p_words) x) q
        where char_length(term) between 1 and 60 and term ~ '^[a-z]' order by term) t
  on conflict (list_id, term) do nothing;
  get diagnostics n = row_count;
  if (select count(*) from juango_group_words where list_id = p_list) > 2000 then raise exception '每個共同清單最多 2000 個字'; end if;
  return n;
end $$;

-- 建立共同清單，可以一起放進單字；回傳清單編號
create or replace function public.group_list_add(p_group uuid, p_name text, p_words jsonb default '[]') returns bigint
language plpgsql security definer set search_path = public as $$
declare l bigint; n text := group_name(p_name, 60);
begin
  perform group_check(p_group);
  perform 1 from juango_groups where id = p_group for update;
  if (select count(*) from juango_group_lists where group_id = p_group) >= 30 then raise exception '每個群組最多 30 個共同清單'; end if;
  if exists (select 1 from juango_group_lists where group_id = p_group and name = n) then raise exception '群組裡已有同名的清單'; end if;
  insert into juango_group_lists (group_id, name) values (p_group, n) returning id into l;
  perform group_words_add(l, p_words);
  return l;
end $$;

create or replace function public.group_list_remove(p_list bigint) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform group_of_list(p_list);
  delete from juango_group_lists where id = p_list;
end $$;

create or replace function public.group_list_words(p_list bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform group_of_list(p_list);
  return (select coalesce(jsonb_agg(jsonb_build_object('w', term, 'pos', pos, 'zh', to_jsonb(zh)) order by added_at desc, term), '[]'::jsonb)
          from juango_group_words where list_id = p_list);
end $$;

create or replace function public.group_words_remove(p_list bigint, p_terms text[]) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform group_of_list(p_list);
  delete from juango_group_words where list_id = p_list and term = any (p_terms);
end $$;

revoke all on function public.group_member_left(), public.group_check(uuid, boolean), public.group_of_list(bigint),
  public.group_name(text, int), public.group_enter(uuid, boolean) from public, anon, authenticated;
revoke all on function public.group_mine(), public.group_create(text), public.group_join(text), public.group_leave(uuid),
  public.group_rename(uuid, text), public.group_kick(uuid, text), public.group_words_add(bigint, jsonb),
  public.group_list_add(uuid, text, jsonb), public.group_list_remove(bigint), public.group_list_words(bigint),
  public.group_words_remove(bigint, text[]) from public, anon;
grant execute on function public.group_mine(), public.group_create(text), public.group_join(text), public.group_leave(uuid),
  public.group_rename(uuid, text), public.group_kick(uuid, text), public.group_words_add(bigint, jsonb),
  public.group_list_add(uuid, text, jsonb), public.group_list_remove(bigint), public.group_list_words(bigint),
  public.group_words_remove(bigint, text[]) to authenticated;
