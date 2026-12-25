-- 每 12 小時用 AI 檢查大家看得到的名稱有沒有不雅字眼，搭配 Edge Function name-scan。
-- 在 01、07、20、48、49 之後執行，可以重跑。排程用到 pg_cron 和 pg_net（14_異動紀錄.sql 已經開過）。
--
-- 掃描範圍：玩家名稱、還沒過期的分享清單、群組、群組清單、投稿的出版社／書名／課次。
-- 只把名稱的文字交給 AI，不帶帳號、Email；看過的文字記下來，不會重複問。
--   bad    確定不雅：玩家名稱自動換成「玩家＋6 位數」，原本的名稱不能再用（對方可以自己改別的）；其他種類只列出來
--   unsure 不確定：只列出來
-- 有 bad 或 unsure 才寄信到 ALERT_EMAIL。
--
-- 怎麼看、怎麼處理（SQL Editor）：
--   select * from 管理.名稱掃描;
--   select 管理.換掉玩家名稱('那個名稱');      -- 不確定的，看過覺得要換（只換玩家）
--   select 管理.擋下名稱('那個名稱');          -- 玩家、群組、清單都換成系統名稱，投稿退回，之後不能再用（後台的「擋下」）
--   select 管理.名稱沒問題('那個名稱');        -- 誤判：以後不再列出，也可以再使用（已經換掉的要請對方自己改回來）

create table if not exists public.juango_name_checks (
  text       text primary key,
  verdict    text not null check (verdict in ('ok', 'unsure', 'bad')),
  reason     text not null default '',
  renamed    int not null default 0,          -- 換掉了幾處（自動掃描只換玩家，人工擋下包含群組和清單）
  checked_at timestamptz not null default now()
);
create table if not exists public.juango_name_scan (
  id         boolean primary key default true check (id),
  started_at timestamptz not null
);
alter table public.juango_name_checks enable row level security;
alter table public.juango_name_scan   enable row level security;
revoke all on public.juango_name_checks, public.juango_name_scan from public, anon, authenticated;
comment on table public.juango_name_checks is '[捲字] AI 檢查過的名稱和結果（不含帳號）';
comment on table public.juango_name_scan is '[捲字] 上一次名稱掃描的時間';

-- 大家看得到的名稱。系統給的「玩家＋6 位數」不用看
create or replace function public.name_scan_sources() returns table (kind text, text text)
language sql stable security definer set search_path = public as $$
  select '玩家名稱', p.name from juango_battle_players p where p.name !~ '^玩家[0-9]{4,6}$'
  union select '分享清單', l.name from juango_shared_lists l where l.expires_at > now()
  union select '群組', g.name from juango_groups g
  union select '群組清單', l.name from juango_group_lists l
  union select '投稿', x from juango_book_submissions s, unnest(array[s.publisher, s.book, s.lesson]) x
    where s.status <> 'rejected' and x <> ''
$$;

-- 開始一輪。函式的網址是公開的，10 分鐘內重叫就不做；順便清掉已經沒人用、也沒問題的紀錄
create or replace function public.name_scan_start() returns boolean
language plpgsql security definer set search_path = public as $$
begin
  insert into juango_name_scan (started_at) values (now())
  on conflict (id) do update set started_at = now() where juango_name_scan.started_at < now() - interval '10 minutes';
  if not found then return false; end if;
  delete from juango_name_checks c where verdict = 'ok' and not exists (select 1 from name_scan_sources() s where s.text = c.text);
  return true;
end $$;

-- 還沒看過的名稱
create or replace function public.name_scan_take(p_limit int) returns text[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(t), '{}') from (
    select distinct s.text as t from name_scan_sources() s
    where not exists (select 1 from juango_name_checks c where c.text = s.text)
    order by t limit p_limit) x
$$;

-- 換掉用這個名稱的玩家，回傳換了幾位。內部用
create or replace function public.name_scan_rename(p_text text) returns int
language plpgsql security definer set search_path = public as $$
declare u uuid; n int := 0;
begin
  for u in select user_id from juango_battle_players where name = p_text for update loop
    update juango_battle_players set name = battle_new_name() where user_id = u;
    n := n + 1;
  end loop;
  if n > 0 then insert into juango_battle_locked_names (name) values (p_text) on conflict do nothing; end if;
  return n;
end $$;

-- 記下結果：[{"text":"…","verdict":"ok|unsure|bad","reason":"…"}]。回傳要寫進通知信的
create or replace function public.name_scan_save(p_results jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r record; n int; kinds text; found_ jsonb := '[]';
begin
  for r in select distinct on (x.text) x.text, x.verdict, left(coalesce(x.reason, ''), 100) as reason
           from jsonb_to_recordset(p_results) x(text text, verdict text, reason text)
           where x.text is not null and x.verdict in ('ok', 'unsure', 'bad') loop
    select string_agg(kind, '、' order by kind) into kinds from name_scan_sources() s where s.text = r.text;
    insert into juango_name_checks (text, verdict, reason) values (r.text, r.verdict, r.reason) on conflict do nothing;
    continue when not found or kinds is null or r.verdict = 'ok';   -- 看過了，或問 AI 的時候已經改掉
    n := case when r.verdict = 'bad' then name_scan_rename(r.text) else 0 end;
    update juango_name_checks set renamed = n where text = r.text;
    found_ := found_ || jsonb_build_object('text', r.text, 'kind', kinds, 'verdict', r.verdict, 'reason', r.reason, 'renamed', n);
  end loop;
  return found_;
end $$;

revoke all on function public.name_scan_sources(), public.name_scan_start(), public.name_scan_take(int),
  public.name_scan_rename(text), public.name_scan_save(jsonb) from public, anon, authenticated;
grant execute on function public.name_scan_start(), public.name_scan_take(int), public.name_scan_save(jsonb) to service_role;

create schema if not exists 管理;
create or replace view 管理.名稱掃描 as
select c.text as "名稱", case c.verdict when 'bad' then '不雅' else '不確定' end as "結果", c.reason as "原因",
       coalesce((select string_agg(kind, '、' order by kind) from public.name_scan_sources() s where s.text = c.text), '（已經沒有人使用）') as "用在哪裡",
       c.renamed as "換掉幾位玩家", c.checked_at at time zone 'Asia/Taipei' as "檢查時間"
from public.juango_name_checks c where c.verdict <> 'ok' order by c.checked_at desc;
revoke all on 管理.名稱掃描 from public, anon, authenticated;

create or replace function 管理.換掉玩家名稱(p_text text) returns text
language plpgsql set search_path = public as $$
declare n int := name_scan_rename(p_text);
begin
  if n = 0 then return '沒有玩家使用這個名稱'; end if;
  insert into juango_name_checks (text, verdict, reason, renamed) values (p_text, 'bad', '人工判斷', n)
  on conflict (text) do update set verdict = 'bad', renamed = juango_name_checks.renamed + n;
  return '已換掉 ' || n || ' 位玩家的名稱';
end $$;
-- 人工看過這個名稱：檢舉一起結案，因為檢舉被鎖住改名的人（07_排位賽.sql battle_report）解開。內部用
create or replace function public.name_reports_close(p_text text, p_status text) returns void
language plpgsql security definer set search_path = public as $$
begin
  update juango_battle_players p set name_locked = false where name_locked
    and exists (select 1 from juango_nickname_reports r where r.target = p.user_id and r.nickname = p_text and r.status in ('pending', 'locked'));
  update juango_nickname_reports set status = p_status where nickname = p_text and status in ('pending', 'locked');
  -- 檢舉電腦玩家會馬上停用那個名稱；看過沒問題就放回來
  if p_status = 'dismissed' then delete from juango_battle_bot_removed where name = p_text; end if;
end $$;
revoke all on function public.name_reports_close(text, text) from public, anon, authenticated;

-- 人工擋下：不刪任何東西。自動掃描不會走這裡，AI 不能自己改群組。分享清單的到期時間會因為更新重新計算
create or replace function 管理.擋下名稱(p_text text) returns text
language plpgsql set search_path = public as $$
declare
  players int := name_scan_rename(p_text); groups_ int; lists int; shared int; books int; total int;
  tail constant text := lpad(floor(random() * 1000000)::text, 6, '0');
begin
  update juango_groups set name = '群組' || tail where name = p_text;
  get diagnostics groups_ = row_count;
  update juango_group_lists set name = '清單' || tail where name = p_text;
  get diagnostics lists = row_count;
  update juango_shared_lists set name = '清單' || tail where name = p_text and expires_at > now();
  get diagnostics shared = row_count;
  update juango_book_submissions set status = 'rejected', note = '名稱不適合公開，請修改後再投稿。', reviewed_at = now()
    where status <> 'rejected' and p_text in (publisher, book, lesson)
      and not (status = 'approved' and replaces is not null);   -- 已經併回去的修訂不用動，原本那一課會處理
  get diagnostics books = row_count;
  total := players + groups_ + lists + shared + books;
  insert into juango_battle_locked_names (name) values (p_text) on conflict do nothing;
  perform name_reports_close(p_text, 'confirmed');
  insert into juango_name_checks (text, verdict, reason, renamed) values (p_text, 'bad', '人工判斷', total)
  on conflict (text) do update set verdict = 'bad', renamed = juango_name_checks.renamed + total;
  return case when total = 0 then '已經沒有人使用，之後也不能再用' else '已換掉 ' || concat_ws('、',
    case when players > 0 then players || ' 位玩家' end, case when groups_ > 0 then groups_ || ' 個群組' end,
    case when lists + shared > 0 then lists + shared || ' 個清單' end, case when books > 0 then '退回 ' || books || ' 份投稿' end) end;
end $$;
create or replace function 管理.名稱沒問題(p_text text) returns text
language plpgsql set search_path = public as $$
begin
  insert into juango_name_checks (text, verdict, reason) values (p_text, 'ok', '人工判斷')
  on conflict (text) do update set verdict = 'ok', reason = '人工判斷';
  delete from juango_battle_locked_names where name = p_text;
  perform name_reports_close(p_text, 'dismissed');
  return '好，以後不再列出';
end $$;
revoke all on function 管理.換掉玩家名稱(text), 管理.擋下名稱(text), 管理.名稱沒問題(text) from public, anon, authenticated;

-- 每天台灣時間 04:00、16:00 各一次（部署時加 --no-verify-jwt）
create extension if not exists pg_cron;
create extension if not exists pg_net;
select cron.unschedule('name-scan') where exists (select 1 from cron.job where jobname = 'name-scan');
select cron.schedule('name-scan', '0 8,20 * * *',
  $$select net.http_post('https://zqvxfundqjegjveifqus.supabase.co/functions/v1/name-scan', '{}'::jsonb)$$);
