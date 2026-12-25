-- 後台（捲字 Adm）對一個帳號的操作：送、延長、收回 Pro，停用帳號，只通知這個人。
-- 只有 functions/admin-data 會叫（綁定的裝置＋Face ID）。要在 12、46、63 之後，可以重跑。

-- 到期日是 null 就是收回。只動送的（entitlements）；自己買的在 user_subscriptions，不受影響。
-- 回 ok／none（本來就沒有送的）／paid（收回了，但還有自己買的）／gone
create or replace function public.admin_pro_set(p_user uuid, p_until timestamptz) returns text
language plpgsql security definer set search_path = public as $$
declare v_old jsonb;
begin
  if not exists (select 1 from auth.users where id = p_user) then return 'gone'; end if;
  if p_until is not null and not (p_until > now() and p_until < now() + interval '10 years') then raise exception '到期日要在現在之後、十年之內'; end if;
  select to_jsonb(e) into v_old from entitlements e where user_id = p_user and entitlement = 'juango_pro' for update;
  if v_old is null and p_until is null then return 'none'; end if;
  if v_old is not null then perform admin_data_save('entitlements', 'UPDATE', v_old, array['status', 'expires_at', 'updated_at']); end if;
  if p_until is null then
    update entitlements set status = 'expired', updated_at = now() where user_id = p_user and entitlement = 'juango_pro';
    return case when juango_pro_expires_at(p_user) > now() then 'paid' else 'ok' end;
  end if;
  insert into entitlements (user_id, entitlement, source, status, expires_at) values (p_user, 'juango_pro', 'promo', 'active', p_until)
  on conflict (user_id, entitlement) do update set status = 'active', expires_at = excluded.expires_at, updated_at = now();
  return 'ok';
end $$;

-- 停用：不能再登入，所有裝置登出（已經拿到的通行證最多一小時後失效）。資料都留著，解除就恢復。
-- 開發帳號不能停用，免得把自己鎖在外面。回 ok／dev／gone
create or replace function public.admin_account_ban(p_user uuid, p_ban boolean) returns text
language plpgsql security definer set search_path = public as $$
declare v_old jsonb;
begin
  if p_ban and exists (select 1 from juango_dev_testers where user_id = p_user) then return 'dev'; end if;
  select jsonb_build_object('id', id, 'banned_until', banned_until) into v_old from auth.users where id = p_user for update;
  if v_old is null then return 'gone'; end if;
  perform admin_data_save('auth.users', 'UPDATE', v_old, array['banned_until']);
  update auth.users set banned_until = case when p_ban then now() + interval '100 years' end where id = p_user;   -- 不用 infinity：登入伺服器讀不懂
  if p_ban then
    delete from auth.sessions where user_id = p_user;
    delete from juango_battle_queue where user_id = p_user;
  end if;
  return 'ok';
end $$;

-- 只推播給這個人的手機。回要送到幾支；0 是沒有登記過的手機（沒開通知），什麼都不送
create or replace function public.admin_notify(p_user uuid, p_title text, p_body text) returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  select count(*) into n from juango_push_tokens where user_id = p_user;
  if n > 0 then insert into juango_announcements (title, body, audience, target_user) values (p_title, p_body, 'all', p_user); end if;
  return n;
end $$;

-- 一個人的購買（RevenueCat webhook 寫進 user_subscriptions 的）和送的 Pro。給 admin-monitor 看，只讀；沒有這個人回 null
create or replace function public.admin_person_more(p_user uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('email', u.email, 'pro_until', juango_pro_expires_at(u.id),
    'bought', (select coalesce(jsonb_agg(jsonb_build_object('product', product_id, 'platform', platform, 'kind', kind, 'status', status,
                 'purchased_at', purchased_at, 'expires_at', expires_at,
                 'sandbox', sandbox, 'price', price, 'offer_code', offer_code) order by purchased_at desc nulls last, id desc), '[]') from user_subscriptions where user_id = u.id))
  from auth.users u where u.id = p_user
$$;
revoke all on function public.admin_person_more(uuid) from public, anon, authenticated;
grant execute on function public.admin_person_more(uuid) to service_role;

revoke all on function public.admin_pro_set(uuid, timestamptz), public.admin_account_ban(uuid, boolean), public.admin_notify(uuid, text, text) from public, anon, authenticated;
grant execute on function public.admin_pro_set(uuid, timestamptz), public.admin_account_ban(uuid, boolean), public.admin_notify(uuid, text, text) to service_role;
