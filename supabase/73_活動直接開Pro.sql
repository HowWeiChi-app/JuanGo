-- 社群活動「發一篇文，免費用一年」改成伺服器直接開 Pro（不再發 App Store／Google Play 兌換碼）。
-- 在 07_排位賽.sql（entitlements）、17_社群活動.sql 之後執行，可重跑。正式資料庫只跑這個檔，不要重跑 17（會蓋掉 25 的 promo_apply）。
--
-- 為什麼改：Google Play 的訂閱兌換碼最多只能送 3–90 天，送不了一年；App Store 優惠代碼到期後預設會自動續訂。
-- 改成兌換頁（官網 redeem/）用 Email 對到捲字帳號，在 entitlements 寫一筆 promo 的 juango_pro，一年後自動結束、不會扣款。
-- 捲字 iOS／Android 都讀伺服器的 Pro 到期日（juango_pro_expires_at 取所有來源的最晚日期），App 不用改。
--
-- 也一起修：官網和活動辦法寫「任何平台的公開貼文都收」，但 17 的 post_platform 只允許 instagram、threads。

-- ------------------------------------------------------------------ 貼文平台：跟官網表單同一份清單
alter table public.promo_claims drop constraint if exists promo_claims_post_platform_check;
alter table public.promo_claims add constraint promo_claims_post_platform_check
  check (post_platform in ('instagram','threads','facebook','tiktok','youtube','x','dcard','xiaohongshu','other'));

-- ------------------------------------------------------------------ 開到哪個帳號、到哪天
alter table public.promo_claims add column if not exists pro_user_id uuid references auth.users on delete set null;
alter table public.promo_claims add column if not exists pro_expires_at timestamptz;
-- 同一個活動，一個捲字帳號只能領一次（用不同 Email 申請也一樣）
create unique index if not exists promo_claims_one_per_account on public.promo_claims (campaign, pro_user_id) where pro_user_id is not null;

-- 用 token 找申請（兌換頁打開時）。多回傳申請的 Email（預先填進兌換頁）和已開通的到期日。
-- code／platform 留著給還沒更新的舊版兌換頁，新的流程不會再有代碼。
create or replace function public.promo_claim_lookup(p_token_hash text) returns jsonb
language sql stable set search_path = public as $$
  select jsonb_build_object(
    'id', c.id, 'app', c.app, 'status', c.status, 'expired', c.token_expires_at < now(),
    'email', c.email, 'pro_expires_at', c.pro_expires_at,
    'code', k.code, 'platform', k.platform)
  from promo_claims c left join promo_codes k on k.claimed_by = c.id
  where c.token_hash = p_token_hash and c.status in ('sent','redeemed')
$$;

-- 兌換頁按「啟用」：用 Email 找捲字帳號，開一年捲字 Pro。整件事在同一筆交易裡做完。
-- 回傳 {status:'granted', expires_at, already} 或 {error: not_found | expired | invalid | no_account | used_account}。
--  · 同一個連結再按一次：回傳第一次的結果（already = true），不會再加時間
--  · 找不到帳號：不消耗連結，使用者登入 App 後可以再按
--  · 已經有更久的 Pro（訂閱、衝刺包、測試版）：不縮短，帳號的 Pro 到期日照樣取最晚的；活動送的一年不和現有的 Pro 累加
create or replace function public.promo_grant_pro(p_token_hash text, p_email text) returns jsonb
language plpgsql security definer set search_path = public, auth as $$
declare c promo_claims; u uuid; v_exp timestamptz;
begin
  select * into c from promo_claims where token_hash = p_token_hash and status in ('sent','redeemed') for update;
  if c.id is null then return jsonb_build_object('error', 'not_found'); end if;
  if c.status = 'redeemed' then
    return jsonb_build_object('status', 'granted', 'expires_at', c.pro_expires_at, 'already', true);
  end if;
  if c.token_expires_at < now() then return jsonb_build_object('error', 'expired'); end if;
  if c.app <> 'juango' then return jsonb_build_object('error', 'invalid'); end if;

  select id into u from auth.users where lower(email) = lower(btrim(p_email)) order by created_at limit 1;
  if u is null then return jsonb_build_object('error', 'no_account'); end if;
  if exists (select 1 from promo_claims where campaign = c.campaign and pro_user_id = u and id <> c.id) then
    return jsonb_build_object('error', 'used_account');
  end if;

  v_exp := now() + interval '1 year';
  insert into entitlements (user_id, entitlement, source, product_id, status, expires_at)
  values (u, 'juango_pro', 'promo', 'promo_' || c.campaign, 'active', v_exp)
  on conflict (user_id, entitlement) do update
    set expires_at = excluded.expires_at, status = 'active', source = 'promo', product_id = excluded.product_id, updated_at = now()
    -- canceled 也算有效（juango_pro_expires_at），只有比較短或已經 expired 才換成活動的一年
    where entitlements.expires_at < excluded.expires_at or entitlements.status = 'expired';
  update promo_claims set status = 'redeemed', pro_user_id = u, pro_expires_at = v_exp where id = c.id;
  return jsonb_build_object('status', 'granted', 'expires_at', v_exp, 'already', false);
exception when unique_violation then
  return jsonb_build_object('error', 'used_account');
end $$;

-- 只有 Edge Function（service role）能呼叫，否則任何人都能替自己開 Pro
revoke all on function public.promo_claim_lookup(text), public.promo_grant_pro(text, text) from public, anon, authenticated;
grant execute on function public.promo_claim_lookup(text), public.promo_grant_pro(text, text) to service_role;
