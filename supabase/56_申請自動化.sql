-- 申請自動處理，搭配 Edge Function auto-review（每 10 分鐘一次）和 beta-admin（後台按鈕）。
-- 在 21、25、49、55 之後執行，可以重跑。排程用到 pg_cron 和 pg_net（14_異動紀錄.sql 已經開過）。
--
--   測試版申請  Email 驗證過、登入過、真的用過捲字的帳號，自動開 3 個月 Pro 並寄信；每個帳號一次、一天最多 20 個，超過就寄信通知，隔天繼續
--   課本投稿    AI 先看：沒問題公開、有問題附原因退回、不確定留給人看並寄信
--   社群活動    AI 只寫建議，核准和寄啟用信要在後台按
--
-- 暫停自動處理：select cron.unschedule('auto-review');
-- 恢復：重跑這個檔案。

-- ------------------------------------------------------------------ 測試版申請
alter table public.beta_applicants add column if not exists auto_claimed_at timestamptz;   -- 自動開 Pro 佔到名額的時間（算每日上限）
alter table public.beta_applicants add column if not exists pro_expires_at timestamptz;    -- 第一次決定的到期日，重試都用這個，不會越開越久
alter table public.beta_applicants add column if not exists pro_try_at timestamptz;        -- 正在開；5 分鐘內別人不能再動
alter table public.beta_applicants add column if not exists pro_mailed_at timestamptz;     -- 通知信寄出的時間（這一欄加上之前開的是空白）

-- 每天只寄一次的通知（72_即時通知.sql 之後改用 notice_take，這裡和 reports_new 不再使用）
create table if not exists public.juango_auto_notice (
  key text primary key,
  day date not null
);
alter table public.juango_auto_notice enable row level security;
revoke all on public.juango_auto_notice from public, anon, authenticated;
comment on table public.juango_auto_notice is '[捲字] 自動處理的通知信最後寄出的日期';

create or replace function public.auto_notice(p_key text) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  insert into juango_auto_notice (key, day) values (p_key, (now() at time zone 'Asia/Taipei')::date)
  on conflict (key) do update set day = excluded.day where juango_auto_notice.day < excluded.day;
  return found;
end $$;

-- 可以自動開的申請。零記共用同一個登入，所以要有捲字自己的資料才算用過捲字
create or replace function public.beta_auto_ready() returns table (id uuid, user_id uuid)
language sql stable security definer set search_path = public, auth as $$
  select distinct on (u.id) a.id, u.id
  from beta_applicants a join auth.users u on lower(u.email) = a.email
  where a.app = 'juango' and a.pro_granted_at is null and a.ignored_at is null and a.auto_claimed_at is null
    and u.email_confirmed_at is not null and u.last_sign_in_at is not null
    and (exists (select 1 from juango_battle_players p where p.user_id = u.id) or exists (select 1 from juango_user_backups b where b.user_id = u.id))
    and not has_pro(u.id) and not has_pro(u.id, 'gos_pro')
    and not exists (select 1 from beta_applicants o where o.pro_user_id = u.id)
  order by u.id, a.created_at
$$;

-- 佔名額：先記下帳號和到期日再去開，中途失敗下一次用同一個到期日重試，也不會再佔一個名額。
-- 回傳 { grant: 要開的, mail: 開好但信還沒寄的, waiting: 今天排不進去的人數, stuck: 佔了超過一天還沒開成的人數 }
create or replace function public.beta_auto_claim(p_daily int default 20) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_day timestamptz := date_trunc('day', now() at time zone 'Asia/Taipei') at time zone 'Asia/Taipei'; v_left int; v_grant jsonb; v_mail jsonb;
begin
  perform pg_advisory_xact_lock(hashtext('juango_beta_auto'));
  select greatest(0, p_daily - count(*)) into v_left from beta_applicants where auto_claimed_at >= v_day;
  update beta_applicants a set auto_claimed_at = now(), pro_user_id = r.user_id, pro_expires_at = coalesce(a.pro_expires_at, now() + interval '3 months')
    from (select t.id, t.user_id from beta_auto_ready() t join beta_applicants b on b.id = t.id order by b.created_at limit v_left) r
   where a.id = r.id;
  with t as (
    update beta_applicants set pro_try_at = now()
     where auto_claimed_at is not null and pro_granted_at is null and ignored_at is null and pro_user_id is not null
       and (pro_try_at is null or pro_try_at < now() - interval '5 minutes')
    returning id, pro_user_id, pro_expires_at, email, nickname, auto_claimed_at)
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'user_id', pro_user_id, 'expires_at', pro_expires_at, 'email', email, 'nickname', nickname) order by auto_claimed_at), '[]')
    into v_grant from t;
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'email', email, 'nickname', nickname)), '[]') into v_mail
    from beta_applicants where auto_claimed_at is not null and pro_granted_at < now() - interval '5 minutes' and pro_mailed_at is null and ignored_at is null;
  return jsonb_build_object('grant', v_grant, 'mail', v_mail, 'waiting', (select count(*) from beta_auto_ready()),
    'stuck', (select count(*) from beta_applicants where auto_claimed_at < now() - interval '1 day' and pro_granted_at is null and ignored_at is null));
end $$;

-- 後台手動開：正在開就回 null；到期日只決定一次
create or replace function public.beta_manual_claim(p_id uuid, p_expires timestamptz) returns timestamptz
language sql security definer set search_path = public as $$
  update beta_applicants set pro_try_at = now(), pro_expires_at = case when pro_expires_at > now() then pro_expires_at else p_expires end
   where id = p_id and pro_granted_at is null and (pro_try_at is null or pro_try_at < now() - interval '5 minutes')
  returning pro_expires_at
$$;
-- 沒開成：讓人可以馬上再按
create or replace function public.beta_try_done(p_id uuid) returns void
language sql security definer set search_path = public as $$
  update beta_applicants set pro_try_at = null where id = p_id and pro_granted_at is null
$$;
-- 寄信前先記，寄失敗再清掉：同一封不會寄兩次
create or replace function public.beta_mail_take(p_id uuid) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  update beta_applicants set pro_mailed_at = now() where id = p_id and pro_mailed_at is null and pro_granted_at is not null;
  return found;
end $$;
create or replace function public.beta_mail_undo(p_id uuid) returns void
language sql security definer set search_path = public as $$
  update beta_applicants set pro_mailed_at = null where id = p_id
$$;

-- ------------------------------------------------------------------ 課本投稿
alter table public.juango_book_submissions add column if not exists ai_verdict text check (ai_verdict in ('ok', 'bad', 'unsure'));
alter table public.juango_book_submissions add column if not exists ai_reason text not null default '';   -- 給開發者看的，不會顯示給投稿的人
alter table public.juango_book_submissions add column if not exists ai_try_at timestamptz;
alter table public.juango_book_submissions add column if not exists ai_tries int not null default 0;
alter table public.juango_book_submissions add column if not exists notified_at timestamptz;              -- 「要你看」的信寄出的時間

-- 每人每天請 AI 看幾份。另外記，投稿後收回再投也算
create table if not exists public.juango_book_review_days (
  user_id uuid not null references auth.users on delete cascade,
  day     date not null,
  n       int not null default 0,
  primary key (user_id, day)
);
alter table public.juango_book_review_days enable row level security;
revoke all on public.juango_book_review_days from public, anon, authenticated;
comment on table public.juango_book_review_days is '[捲字] 每人每天請 AI 審了幾份課本投稿';

-- 拿一份來看。超過每人每天 10 份、全部每天 100 份的留到隔天；試過 3 次都沒結果就留給人看
create or replace function public.book_review_take(p_user_daily int default 10, p_daily int default 100) returns jsonb
language plpgsql security definer set search_path = public as $$
declare d date := (now() at time zone 'Asia/Taipei')::date; s juango_book_submissions;
begin
  perform pg_advisory_xact_lock(hashtext('juango_book_review'));
  update juango_book_submissions set ai_verdict = 'unsure', ai_reason = 'AI 沒有回應'
   where status = 'pending' and ai_verdict is null and ai_tries >= 3 and ai_try_at < now() - interval '5 minutes';
  delete from juango_book_review_days where day < d - 7;
  if (select coalesce(sum(n), 0) from juango_book_review_days where day = d) >= p_daily then return null; end if;
  select * into s from juango_book_submissions b
   where b.status = 'pending' and b.ai_verdict is null and b.ai_tries < 3 and b.user_id is not null
     and (b.ai_try_at is null or b.ai_try_at < now() - interval '5 minutes')
     and coalesce((select n from juango_book_review_days r where r.user_id = b.user_id and r.day = d), 0) < p_user_daily
   order by b.id limit 1 for update;
  if not found then return null; end if;
  update juango_book_submissions set ai_try_at = now(), ai_tries = ai_tries + 1 where id = s.id;
  insert into juango_book_review_days values (s.user_id, d, 1)
  on conflict (user_id, day) do update set n = juango_book_review_days.n + 1;
  return jsonb_build_object('id', s.id, 'publisher', s.publisher, 'book', s.book, 'lesson', s.lesson, 'words', s.words, 'rev', s.rev);
end $$;

-- 存結果。人已經處理過的、看的時候投稿的人又改過的（p_rev 不同）不動。
-- 書名不在列表、同一課已經有別人公開的，都留給人決定。回傳最後的結果
drop function if exists public.book_review_save(bigint, text, text, text);
create or replace function public.book_review_save(p_id bigint, p_verdict text, p_reason text, p_note text, p_rev int default null) returns text
language plpgsql security definer set search_path = public as $$
declare s juango_book_submissions; v text := p_verdict; r text := left(coalesce(p_reason, ''), 200);
begin
  if v not in ('ok', 'bad', 'unsure') then raise exception 'bad verdict'; end if;
  select * into s from juango_book_submissions where id = p_id and status = 'pending' and ai_verdict is null and rev = coalesce(p_rev, rev) for update;
  if not found then return null; end if;
  if v = 'ok' and s.catalog_id is null then
    v := 'unsure'; r := '書名不在課本列表';
  elsif v = 'ok' and s.replaces is not null and not exists (select 1 from juango_book_submissions o where o.id = s.replaces and o.status = 'approved') then
    v := 'unsure'; r := '原本公開的投稿已下架';
  elsif v = 'ok' and s.replaces is not null and s.base_rev is distinct from (select o.rev from juango_book_submissions o where o.id = s.replaces) then
    v := 'unsure'; r := '公開的內容在此修訂之後有更動，請比對差異';
  elsif v = 'ok' and exists (select 1 from juango_book_submissions o where o.status = 'approved' and o.replaces is null and o.id is distinct from s.replaces
      and o.catalog_id = s.catalog_id and (o.lesson_no = s.lesson_no or lower(o.lesson) = lower(s.lesson))) then
    v := 'unsure'; r := '同一課已經有公開的單字';
  end if;
  update juango_book_submissions set ai_verdict = v, ai_reason = r,
    status = case v when 'ok' then 'approved' when 'bad' then 'rejected' else status end,
    note = case v when 'bad' then left(coalesce(p_note, ''), 200) else note end,
    reviewed_at = case when v = 'unsure' then reviewed_at else now() end
   where id = p_id;
  return v;
end $$;

-- 還沒寄信通知的不確定投稿；寄出後記下來
create or replace function public.book_review_unsure() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'publisher', publisher, 'book', book, 'lesson', lesson, 'word_count', word_count, 'reason', ai_reason) order by id), '[]')
  from juango_book_submissions where status = 'pending' and ai_verdict = 'unsure' and notified_at is null
$$;
create or replace function public.book_review_notified(p_ids jsonb) returns void
language sql security definer set search_path = public as $$
  update juango_book_submissions set notified_at = now() where id in (select x::bigint from jsonb_array_elements_text(p_ids) x)
$$;

-- ------------------------------------------------------------------ 社群活動：AI 只寫建議
alter table public.promo_claims add column if not exists ai_note text;
alter table public.promo_claims add column if not exists ai_try_at timestamptz;
alter table public.promo_claims add column if not exists ai_tries int not null default 0;

create or replace function public.promo_review_take() returns jsonb
language plpgsql security definer set search_path = public as $$
declare c promo_claims;
begin
  update promo_claims set ai_note = 'AI 沒有回應，請自己看截圖' where status = 'pending' and ai_note is null and ai_tries >= 3 and ai_try_at < now() - interval '5 minutes';
  select * into c from promo_claims where status = 'pending' and ai_note is null and ai_tries < 3
    and (ai_try_at is null or ai_try_at < now() - interval '5 minutes') order by created_at limit 1 for update skip locked;
  if not found then return null; end if;
  update promo_claims set ai_try_at = now(), ai_tries = ai_tries + 1 where id = c.id;
  return jsonb_build_object('id', c.id, 'platform', c.post_platform, 'post_url', c.post_url, 'likes', c.likes, 'views', c.views, 'proof', c.proof_image_path);
end $$;
create or replace function public.promo_review_save(p_id uuid, p_note text) returns void
language sql security definer set search_path = public as $$
  update promo_claims set ai_note = left(p_note, 300) where id = p_id and status = 'pending' and ai_note is null
$$;
-- 等著人看的件數（AI 看過的才算）
create or replace function public.promo_review_waiting() returns int
language sql stable security definer set search_path = public as $$
  select count(*)::int from promo_claims where status = 'pending' and ai_note is not null
$$;

-- ------------------------------------------------------------------ 後台按鈕（Edge Function beta-admin 驗過後台密碼才呼叫）
create or replace function public.admin_review_list() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'books', (select coalesce(jsonb_agg(x), '[]') from (
      select b.id, b.publisher, b.book, b.lesson, b.word_count, b.status, b.note, b.ai_verdict, b.ai_reason, b.created_at, b.reviewed_at, p.name as player, b.words, b.replaces, b.catalog_id is not null as listed,
             (select jsonb_build_object('publisher', o.publisher, 'book', o.book, 'lesson', o.lesson, 'words', o.words) from juango_book_submissions o where o.id = b.replaces and b.status <> 'approved') as old
      from juango_book_submissions b left join juango_battle_players p on p.user_id = b.user_id
      order by b.status = 'pending' desc, b.id desc limit 100) x),
    'names', (select coalesce(jsonb_agg(x), '[]') from (
      select c.text, c.verdict, c.reason, c.renamed, c.checked_at,
             (select string_agg(kind, '、' order by kind) from name_scan_sources() s where s.text = c.text) as used_in
      from juango_name_checks c where c.verdict <> 'ok' order by c.checked_at desc limit 100) x),
    -- 玩家檢舉的名稱，還沒看過的。不列是誰檢舉的
    'reported', (select coalesce(jsonb_agg(x), '[]') from (
      select r.nickname as text, count(distinct r.reporter) as people, array_agg(distinct r.reason) as reasons, max(r.created_at) as created_at,
             r.target is null as bot, p.name as now_name, upper(p.pid) as pid, (select email from auth.users u where u.id = r.target) as email,
             coalesce(p.name_locked, false) as locked
      from juango_nickname_reports r left join juango_battle_players p on p.user_id = r.target
      where r.status in ('pending', 'locked') group by r.nickname, r.target, p.name, p.pid, p.name_locked order by max(r.created_at) desc limit 100) x),
    'promo', (select coalesce(jsonb_agg(x), '[]') from (
      select id, email, post_url, post_platform, likes, views, app, device, status, review_note, ai_note, proof_image_path is not null as has_proof, created_at, sent_at
      from promo_claims order by status = 'pending' desc, created_at desc limit 100) x))
$$;
create or replace function public.admin_book_decide(p_id bigint, p_ok boolean, p_note text default '') returns text
language sql security definer set search_path = public as $$
  select case when p_ok then 管理.核准投稿(p_id) else 管理.退回投稿(p_id, p_note) end
$$;
create or replace function public.admin_name_decide(p_text text, p_bad boolean) returns text
language sql security definer set search_path = public as $$
  select case when p_bad then 管理.擋下名稱(p_text) else 管理.名稱沒問題(p_text) end
$$;
-- 單字回報：fixed 已修正、wontfix 不處理、pending 改回待處理
create or replace function public.admin_report_status(p_id bigint, p_status text) returns text
language plpgsql security definer set search_path = public as $$
begin
  update juango_word_reports set status = p_status where id = p_id;
  return case when found then 'ok' else 'gone' end;
end $$;
-- 有測試用的 Google 群組時（secret PLAY_GROUP），Android 申請自動寄 Play 封測信：先標記再寄，重疊呼叫不會重複寄。一天最多 50 封
drop function if exists public.play_invite_take(int);
create or replace function public.play_invite_take(p_limit int, p_daily int default 50) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare v_left int; v_out jsonb;
begin
  perform pg_advisory_xact_lock(hashtext('play_invite'));
  select p_daily - count(*) into v_left from beta_applicants where play_invited_at >= date_trunc('day', now() at time zone 'Asia/Taipei') at time zone 'Asia/Taipei';
  with x as (
    update beta_applicants set play_invited_at = now() where id in (
      select id from beta_applicants where app = 'juango' and os = 'android' and ignored_at is null and play_invited_at is null
      order by created_at limit greatest(0, least(p_limit, v_left)))
    returning id, email, nickname, created_at)
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'email', email, 'nickname', nickname) order by created_at), '[]') into v_out from x;
  return v_out;
end $$;
-- 沒寄出去：下次再寄
create or replace function public.play_invite_undo(p_id uuid) returns void
language sql security definer set search_path = public as $$ update beta_applicants set play_invited_at = null where id = p_id $$;
-- 問題回報、聯絡表單：標成已處理或改回來
create or replace function public.admin_report_done(p_table text, p_id text, p_done boolean) returns text
language plpgsql security definer set search_path = public as $$
begin
  if p_table = 'juango_dev_reports' then update juango_dev_reports set done_at = case when p_done then now() end where id::text = p_id;
  elsif p_table = 'contact_messages' then update contact_messages set done_at = case when p_done then now() end where id::text = p_id;
  else return 'gone'; end if;
  return case when found then 'ok' else 'gone' end;
end $$;
-- 近一天新來、還沒處理的回報（auto-review 一天最多寄一封；聯絡表單送出時就寄過了）
create or replace function public.reports_new() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'word', (select count(*) from juango_word_reports where status = 'pending' and created_at > now() - interval '1 day'),
    'dev', (select count(*) from juango_dev_reports where done_at is null and created_at > now() - interval '1 day'),
    'nickname', (select count(distinct nickname) from juango_nickname_reports where status in ('pending', 'locked') and created_at > now() - interval '1 day'))
$$;
-- 只有待審的能核准或退回，寄過信的不會被改回來
create or replace function public.admin_promo_decide(p_id uuid, p_ok boolean, p_note text default '') returns text
language sql security definer set search_path = public as $$
  update promo_claims set status = case when p_ok then 'approved' else 'rejected' end, review_note = nullif(left(p_note, 200), '')
   where id = p_id and status in ('pending', case when p_ok then 'approved' else 'pending' end) returning status
$$;
create or replace function public.admin_promo_proof(p_id uuid) returns text
language sql stable security definer set search_path = public as $$ select proof_image_path from promo_claims where id = p_id $$;

do $$
declare f text;
begin
  foreach f in array array['auto_notice(text)', 'beta_auto_ready()', 'beta_auto_claim(int)', 'beta_manual_claim(uuid, timestamptz)', 'beta_try_done(uuid)',
    'beta_mail_take(uuid)', 'beta_mail_undo(uuid)', 'book_review_take(int, int)', 'book_review_save(bigint, text, text, text, int)', 'book_review_unsure()',
    'book_review_notified(jsonb)', 'promo_review_take()', 'promo_review_save(uuid, text)', 'promo_review_waiting()', 'admin_review_list()',
    'admin_book_decide(bigint, boolean, text)', 'admin_name_decide(text, boolean)', 'admin_report_status(bigint, text)', 'admin_report_done(text, text, boolean)', 'reports_new()', 'play_invite_take(int, int)', 'play_invite_undo(uuid)', 'admin_promo_decide(uuid, boolean, text)', 'admin_promo_proof(uuid)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to service_role', f);
  end loop;
end $$;

-- 活動的函式原本用伺服器金鑰的身分直接寫表，每份申請都會被「可疑異動」當成金鑰外流。改成和其他函式一樣由擁有者寫入
do $$
declare f regprocedure;
begin
  for f in select oid from pg_proc where pronamespace = 'public'::regnamespace and prokind = 'f'
             and proname in ('promo_rate_hit', 'promo_apply', 'promo_issue_code', 'promo_mark_sent', 'promo_unsend', 'promo_cleanup') loop
    execute format('alter function %s security definer', f);
    execute format('revoke all on function %s from public, anon, authenticated', f);
    execute format('grant execute on function %s to service_role', f);
  end loop;
end $$;

-- 每 10 分鐘（部署 auto-review 時加 --no-verify-jwt）
create extension if not exists pg_cron;
create extension if not exists pg_net;
select cron.unschedule('auto-review') where exists (select 1 from cron.job where jobname = 'auto-review');
select cron.schedule('auto-review', '*/10 * * * *',
  $$select net.http_post('https://zqvxfundqjegjveifqus.supabase.co/functions/v1/auto-review', '{}'::jsonb, timeout_milliseconds := 30000)$$);
