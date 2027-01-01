-- 社群活動的個資自動刪除：官網隱私權政策寫「活動結束 90 天後刪除」，這裡每天檢查一次。
-- 在 17_社群活動.sql、25_刪帳號清資料.sql 之後執行，可以重跑。pg_cron 在 14、25 已經開過。
--
-- 每天台灣 03:41（在 04:00 的每日快照之前，快照才不會又存一份；快照本身留 7 天）：
--   1. 結束超過 90 天的活動：刪掉全部申請（17 的 promo_cleanup），截圖放進 storage_trash
--   2. 有上傳、沒送出申請的截圖：放超過一天就刪（送出申請時才上傳，正常幾秒內就會對到申請）
--   3. 限制次數用的 IP 雜湊：超過一天就刪
-- 截圖檔案由 account-cleanup 每小時從 Storage 刪掉。帳號上已經開通的 Pro（entitlements）不受影響。
create or replace function public.promo_cleanup_daily() returns void
language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from promo_claims c join promo_campaigns p on p.id = c.campaign
              where p.ends_at < now() - interval '90 days') then
    insert into storage_trash (bucket, path)
    select 'promo-proofs', p from promo_cleanup() p where p is not null
    on conflict do nothing;
  end if;
  insert into storage_trash (bucket, path)
  select o.bucket_id, o.name from storage.objects o
   where o.bucket_id = 'promo-proofs' and o.created_at < now() - interval '1 day'
     and not exists (select 1 from promo_claims c where c.proof_image_path = o.name)
  on conflict do nothing;
  delete from promo_hits where at < now() - interval '1 day';
end $$;
revoke all on function public.promo_cleanup_daily() from public, anon, authenticated;

select cron.unschedule('promo-cleanup') where exists (select 1 from cron.job where jobname = 'promo-cleanup');
select cron.schedule('promo-cleanup', '41 19 * * *', 'select public.promo_cleanup_daily()');
