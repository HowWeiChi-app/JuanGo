-- 多 App 共用同一個登入（auth.users），資料各 App 自己管，刪除互不影響。
-- 在 25_刪帳號清資料.sql 之後執行，可以重跑。
--
--   delete_my_app_data('juango')        刪掉捲字的所有雲端資料，登入身分留著（零記等其他 App 不受影響）
--   delete_my_app_data('juango', true)  連登入身分一起刪（所有 App 的資料都會被刪）
--   delete_my_account()                 舊版 App 呼叫的名字，改成只刪捲字資料
-- 捲字的資料 = public 裡所有「跟著 auth.users 一起刪」的表（之後新增的表也自動算），
-- 加上課文照片（交給 account-cleanup 排程刪）。新 App 有自己的雲端資料表時，在這裡分開處理。

create or replace function public.delete_my_app_data(p_app text, p_all boolean default false) returns void
language plpgsql security definer set search_path = public as $$
declare u uuid := auth.uid(); r record;
begin
  if u is null then raise exception 'not signed in'; end if;
  if p_all then
    delete from auth.users where id = u;  -- 各表跟著 cascade，25 的觸發器清照片和申請
    return;
  end if;
  if p_app <> 'juango' then raise exception 'unknown app %', p_app; end if;

  insert into storage_trash (bucket, path)
  select bucket_id, name from storage.objects
   where bucket_id = 'textbook-pages' and (storage.foldername(name))[1] = u::text
  on conflict do nothing;

  update juango_word_reports set user_id = null where user_id = u;  -- 回報留著，但不再連到這個帳號
  if to_regclass('public.juango_book_submissions') is not null then
    delete from juango_book_submissions where user_id = u and status <> 'approved';
    update juango_book_submissions set user_id = null where user_id = u;  -- 已公開的課本單字留著，但不再連到這個帳號
  end if;
  delete from entitlements where user_id = u and entitlement = 'juango_pro';  -- gos_pro 是跨 App 的，不動
  for r in
    select c.conrelid::regclass::text t, a.attname col
      from pg_constraint c join pg_attribute a on a.attrelid = c.conrelid and a.attnum = any (c.conkey)
     where c.contype = 'f' and c.confrelid = 'auth.users'::regclass and c.confdeltype = 'c'
       and c.connamespace = 'public'::regnamespace and c.conrelid <> 'public.entitlements'::regclass
  loop
    execute format('delete from %s where %I = $1', r.t, r.col) using u;
  end loop;
end $$;
revoke all on function public.delete_my_app_data(text, boolean) from public, anon;
grant execute on function public.delete_my_app_data(text, boolean) to authenticated;

create or replace function public.delete_my_account() returns void
language sql security definer set search_path = public as $$
  select public.delete_my_app_data('juango')
$$;
revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
