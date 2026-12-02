-- 多 App 共用同一個登入（auth.users），資料各 App 自己管，刪除互不影響。
-- 在 25_刪帳號清資料.sql 之後執行，可以重跑。
--
--   delete_my_app_data('juango')        只刪這個 App 的資料，登入身分留著（零記等其他 App 不受影響）
--   delete_my_app_data('juango', true)  連登入身分一起刪（所有 App 的資料都會被刪）
--   delete_my_account()                 舊版 App 呼叫的名字，改成只刪捲字資料
-- 新 App（校板、零記）有雲端資料時，在下面的 case 加一行它自己的表。

create or replace function public.delete_my_app_data(p_app text, p_all boolean default false) returns void
language plpgsql security definer set search_path = public as $$
declare u uuid := auth.uid();
begin
  if u is null then raise exception 'not signed in'; end if;
  if p_all then
    delete from auth.users where id = u;  -- 各表跟著 cascade，25 的觸發器清照片和申請
    return;
  end if;
  case p_app
    when 'juango' then
      delete from battle_queue where user_id = u;
      delete from battle_matches where p1 = u or p2 = u;
      delete from battle_players where user_id = u;
      delete from books where user_id = u;
      delete from shared_lists where owner = u;
      delete from user_backups where user_id = u;
      delete from ai_usage where user_id = u;
      delete from quota_over where user_id = u;
      delete from user_subscriptions where user_id = u;
      delete from entitlements where user_id = u and entitlement = 'juango_pro';
    else raise exception 'unknown app %', p_app;
  end case;
end $$;
revoke all on function public.delete_my_app_data(text, boolean) from public, anon;
grant execute on function public.delete_my_app_data(text, boolean) to authenticated;

create or replace function public.delete_my_account() returns void
language sql security definer set search_path = public as $$
  select public.delete_my_app_data('juango')
$$;
revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
