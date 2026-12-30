-- 後台通知改成立即：每件事通知一次，不再一天最多一次。要在 14、17、49、55、56 之後，可以重跑。
-- 先執行這個檔案，再部署 auto-review、audit-alert。
--
--   使用者送出的（回報、名稱檢舉、課本投稿、活動申請）  一寫進資料庫就叫 auto-review，處理完馬上通知
--   系統檢查的（測試申請排隊、Pro 開通卡住、可疑異動）  每 10 分鐘檢查，有新的就通知；上面那些漏接時也靠它
--   名稱掃描                                          台灣時間 04:00、16:00

-- 通知過哪些：只記種類和編號，60 天後清掉
create table if not exists 管理.notices (
  key text not null,
  id  text not null,
  at  timestamptz not null default now(),
  primary key (key, id)
);
revoke all on 管理.notices from public, anon, authenticated, service_role;

-- 拿還沒通知過的並記下來，同時叫兩次也只有一邊拿得到。沒有新的回 null；有就回 {"at": 還原用, 種類: 件數}
--   p_group：reports 回報、books 要人看的投稿、books_all 所有待審的投稿（AI 審核關掉時）、
--            promo AI 看過的活動申請、promo_all 所有待審的、beta 排隊和卡住的測試申請、beta_stuck 只看卡住的
create or replace function public.notice_take(p_group text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v jsonb;
begin
  if p_group not in ('reports', 'books', 'books_all', 'promo', 'promo_all', 'beta', 'beta_stuck') then raise exception 'bad group'; end if;
  delete from 管理.notices where at < now() - interval '60 days';
  with due(key, id) as (
    select 'word', id::text from juango_word_reports where p_group = 'reports' and status = 'pending' and created_at > now() - interval '30 days'
    union all select 'dev', id::text from juango_dev_reports where p_group = 'reports' and done_at is null and created_at > now() - interval '30 days'
    -- 同一個名稱還沒處理完，更多人檢舉也只通知一次；結案後又被檢舉算新的
    union all select 'nickname', nickname || '|' || min(id) from juango_nickname_reports
      where p_group = 'reports' and status in ('pending', 'locked') group by nickname having max(created_at) > now() - interval '30 days'
    union all select 'book', id::text from juango_book_submissions
      where p_group in ('books', 'books_all') and status = 'pending' and (ai_verdict = 'unsure' or p_group = 'books_all') and sent_at > now() - interval '30 days'
    union all select 'promo', id::text from promo_claims
      where p_group in ('promo', 'promo_all') and status = 'pending' and (ai_note is not null or p_group = 'promo_all') and created_at > now() - interval '30 days'
    union all select 'waiting', id::text from beta_auto_ready() where p_group = 'beta'
    union all select 'stuck', id::text from beta_applicants
      where p_group in ('beta', 'beta_stuck') and auto_claimed_at < now() - interval '1 day' and pro_granted_at is null and ignored_at is null
  ), new as (insert into 管理.notices (key, id) select d.key, d.id from due d on conflict do nothing returning key)
  select jsonb_object_agg(key, n) into v from (select key, count(*) n from new group by key) x;
  return v || jsonb_build_object('at', now());
end $$;
-- 推播和信都沒送出去：放回去，下一次再通知
create or replace function public.notice_undo(p_at timestamptz) returns void
language sql security definer set search_path = public as $$ delete from 管理.notices where at = p_at $$;

do $$ declare f text; begin
  foreach f in array array['notice_take(text)', 'notice_undo(timestamptz)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to service_role', f);
  end loop;
  -- 第一次執行：現在還沒處理的之前都通知過了，不要再吵一次
  if not exists (select 1 from 管理.notices) then
    perform notice_take(g) from unnest(array['reports', 'books', 'promo', 'beta']) g;
  end if;
end $$;

-- 有新的就馬上叫 auto-review。叫不動不能擋住使用者送出，10 分鐘內排程會補
create extension if not exists pg_cron;
create extension if not exists pg_net;
create or replace function 管理.review_now() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  begin
    perform net.http_post('https://zqvxfundqjegjveifqus.supabase.co/functions/v1/auto-review', '{}'::jsonb, timeout_milliseconds := 30000);
  exception when others then raise warning 'review_now: %', sqlerrm;
  end;
  return null;
end $$;
revoke all on function 管理.review_now() from public, anon, authenticated, service_role;
do $$ declare t text; begin
  foreach t in array array['juango_word_reports', 'juango_dev_reports', 'juango_nickname_reports', 'juango_book_submissions', 'promo_claims'] loop
    execute format('drop trigger if exists review_now on public.%I', t);
    execute format('create trigger review_now after insert on public.%I for each statement execute function 管理.review_now()', t);
  end loop;
  -- 課本投稿改了再送
  drop trigger if exists review_again on public.juango_book_submissions;
  create trigger review_again after update of sent_at on public.juango_book_submissions for each row
    when (new.status = 'pending' and new.sent_at is distinct from old.sent_at) execute function 管理.review_now();
end $$;

-- 排程（14、55 的檔案也改了，重跑不會變回去）
select cron.unschedule(jobname) from cron.job where jobname in ('audit-alert', 'name-scan');
select cron.schedule('audit-alert', '*/10 * * * *',
  $$select net.http_post('https://zqvxfundqjegjveifqus.supabase.co/functions/v1/audit-alert', '{}'::jsonb)$$);
select cron.schedule('name-scan', '0 8,20 * * *',
  $$select net.http_post('https://zqvxfundqjegjveifqus.supabase.co/functions/v1/name-scan', '{}'::jsonb)$$);
