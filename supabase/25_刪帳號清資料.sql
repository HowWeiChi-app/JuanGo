-- 刪帳號清資料：課文照片，和用同一個 Email 送出的活動申請、測試版申請、聯絡表單。
-- 在 24_單字上限提醒.sql 之後執行，可以重複執行（17、21、23 沒跑過的部分會自動略過）。
-- 排程用到 pg_cron 和 pg_net（14_異動紀錄.sql 已經開過）。
--
-- 做在資料庫的觸發器上，所以舊版 App 的「刪除帳號」和後台手動刪帳號都算。
-- 其他資料表（備份、分享清單、對戰、課文書架、訂閱…）本來就跟著 auth.users 一起刪。
-- Storage 的檔案不能用 SQL 刪，由 Edge Function account-cleanup 每小時清。

-- 等著從 Storage 刪掉的檔案
create table if not exists public.storage_trash (
  bucket    text not null,
  path      text not null,
  queued_at timestamptz not null default now(),
  primary key (bucket, path)
);
-- 沒有任何 policy：只能透過下面的函式讀寫
alter table public.storage_trash enable row level security;
revoke all on public.storage_trash from anon, authenticated;

-- 刪帳號後，領過代碼的活動申請只留下這個雜湊（擋重複領取），活動結束 90 天後跟其他申請一起刪
create or replace function public.promo_scrubbed(p text) returns text
language sql immutable as $$
  select 'x:' || encode(sha256(convert_to(p, 'UTF8')), 'hex')
$$;

-- 帳號刪除之前執行。每一段分開處理錯誤：清不掉的記在資料庫的 log，不會讓使用者刪不掉帳號
create or replace function public.account_cleanup() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  -- 只認驗證過的 Email：別人填你的 Email 要驗證碼、沒驗證過的帳號，刪掉時不能動到你的資料
  v_email text := case when old.email_confirmed_at is not null then lower(old.email) end;
begin
  -- 舊的 Storage 版本有外鍵，帳號擁有檔案時會刪不掉：先解除擁有者，檔案之後由排程刪
  begin
    update storage.objects set owner = null where owner = old.id;
  exception when others then
    raise warning 'account_cleanup storage: %', sqlerrm;
  end;

  begin
    if v_email is not null and to_regclass('public.promo_claims') is not null then
      insert into storage_trash (bucket, path)
      select 'promo-proofs', proof_image_path from promo_claims
       where email = v_email and proof_image_path is not null
      on conflict do nothing;
      -- 還沒領到代碼的整筆刪掉
      delete from promo_claims where email = v_email and status in ('pending', 'approved', 'rejected');
      -- 寄過啟用連結的：個資換成雜湊，名額和代碼的紀錄留著
      update promo_claims
         set email = promo_scrubbed(email), post_url = promo_scrubbed(post_url),
             proof_image_path = null, review_note = null
       where email = v_email;
    end if;
  exception when others then
    raise warning 'account_cleanup promo: %', sqlerrm;
  end;

  begin
    if to_regclass('public.beta_applicants') is not null then
      delete from beta_applicants where pro_user_id = old.id or email = v_email;
    end if;
  exception when others then
    raise warning 'account_cleanup beta: %', sqlerrm;
  end;

  begin
    if v_email is not null and to_regclass('public.contact_messages') is not null then
      delete from contact_messages where email = v_email;
    end if;
  exception when others then
    raise warning 'account_cleanup contact: %', sqlerrm;
  end;

  return old;
end $$;
revoke all on function public.account_cleanup() from public, anon, authenticated;

drop trigger if exists juango_cleanup on auth.users;
create trigger juango_cleanup before delete on auth.users
  for each row execute function public.account_cleanup();

-- 和 17_社群活動.sql 的版本一樣，只多了擋「刪帳號後用同一個 Email 或貼文再申請」
do $outer$
begin
  if to_regclass('public.promo_claims') is null then return; end if;
  execute $sql$
    create or replace function public.promo_apply(
      p_email text, p_post_url text, p_post_platform text, p_likes int, p_views int,
      p_app text, p_device text, p_proof text
    ) returns text
    language plpgsql set search_path = public as $$
    declare c promo_campaigns; used int;
    begin
      c := promo_current();
      if c.id is null then return 'closed'; end if;
      perform pg_advisory_xact_lock(hashtext('promo:' || c.id));
      if exists (select 1 from promo_claims where campaign = c.id
                  and (email in (lower(p_email), promo_scrubbed(lower(p_email)))
                       or post_url in (p_post_url, promo_scrubbed(p_post_url)))) then
        return 'duplicate';
      end if;
      select count(*) into used from promo_claims where campaign = c.id and status <> 'rejected';
      if used >= c.quota then return 'closed'; end if;
      insert into promo_claims (campaign, email, post_url, post_platform, likes, views, app, device, proof_image_path)
      values (c.id, lower(p_email), p_post_url, p_post_platform, p_likes, p_views, p_app, p_device, p_proof);
      return 'ok';
    exception when unique_violation then
      return 'duplicate';
    end $$
  $sql$;
end $outer$;

-- 取出要刪的檔案（只給 Edge Function）。順便找出帳號已經不在、照片還在的，
-- 包括這個檔案執行之前就刪掉的帳號。照片的路徑是「使用者 id/頁 id.jpg」
create or replace function public.storage_trash_take(p_limit int default 500)
returns table (bucket text, path text)
language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
begin
  insert into storage_trash (bucket, path)
  select o.bucket_id, o.name from storage.objects o
   where o.bucket_id = 'textbook-pages'
     and split_part(o.name, '/', 1) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
     and not exists (select 1 from auth.users u where u.id::text = split_part(o.name, '/', 1))
  on conflict do nothing;
  return query
    select t.bucket, t.path from storage_trash t order by t.queued_at limit p_limit;
end $$;
revoke all on function public.storage_trash_take(int) from public, anon, authenticated;
grant execute on function public.storage_trash_take(int) to service_role;

-- Storage 刪成功後清掉紀錄
create or replace function public.storage_trash_done(p_bucket text, p_paths text[]) returns void
language sql security definer set search_path = public as $$
  delete from storage_trash where bucket = p_bucket and path = any (p_paths)
$$;
revoke all on function public.storage_trash_done(text, text[]) from public, anon, authenticated;
grant execute on function public.storage_trash_done(text, text[]) to service_role;

-- 每小時呼叫一次 Edge Function（部署時加 --no-verify-jwt）
create extension if not exists pg_cron;
create extension if not exists pg_net;
select cron.unschedule('account-cleanup') where exists (select 1 from cron.job where jobname = 'account-cleanup');
select cron.schedule('account-cleanup', '17 * * * *',
  $$select net.http_post('https://zqvxfundqjegjveifqus.supabase.co/functions/v1/account-cleanup', '{}'::jsonb)$$);
