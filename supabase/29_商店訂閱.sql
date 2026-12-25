-- App Store／Google Play 的購買、續訂、取消、退款寫進 user_subscriptions。
-- 在 12_訂閱.sql 之後執行，可以重複執行。搭配 functions/revenuecat-webhook（只有它能呼叫這裡的函式）。
--
-- Edge Function 把 RevenueCat 的事件整理成一個 jsonb，這裡一次交易做完：
--   同一個事件 id 只處理一次；比資料列舊的事件（晚到的）不蓋掉新狀態。
--   訂閱型一個訂閱一列（original_transaction_id），衝刺包和贊助每買一次一列（transaction_id）。

alter table public.user_subscriptions add column if not exists event_at timestamptz;  -- 這一列最後套用的事件時間
-- 分析用，不影響 Pro：price 是美元；offer_code 是兌換碼的優惠名稱。sandbox（12）會影響衝刺包的天數
alter table public.user_subscriptions add column if not exists price numeric;
alter table public.user_subscriptions add column if not exists offer_code text;
-- 開始記之前的 App Store 紀錄：沙盒的交易編號是 2 開頭的 16 位數
update public.user_subscriptions set sandbox = original_transaction_id ~ '^2[0-9]{15}$' where platform = 'app_store' and sandbox is null;

create table if not exists public.juango_store_events (
  event_id    text primary key,
  type        text not null,
  user_id     uuid references auth.users on delete cascade,
  result      text not null,
  detail      jsonb not null,           -- 整理過的內容（沒有 Email 等個資）
  received_at timestamptz not null default now()
);
comment on table public.juango_store_events is '[捲字] 商店事件紀錄（擋重送；result = no_user 是找不到帳號、要人工處理的）';
-- 沒有任何 policy：App 讀不到
alter table public.juango_store_events enable row level security;
revoke all on public.juango_store_events from anon, authenticated;

-- 回傳 applied、stale（比現有資料舊）、duplicate（處理過了）、no_user（找不到帳號）
create or replace function public.juango_store_apply(p jsonb) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_user uuid;
  v_result text;
  v_n int;
  v_at timestamptz := (p->>'event_at')::timestamptz;
begin
  -- p.users 依優先順序，取第一個還存在的帳號
  select u.id into v_user
    from jsonb_array_elements_text(p->'users') with ordinality as c(id, n)
    join auth.users u on u.id = c.id::uuid
   order by c.n limit 1;

  -- 先佔住事件 id；後面出錯整個交易退回，RevenueCat 重送時會再做一次。
  -- no_user 的可以重送（例如在 RevenueCat 後台按 Retry）再試。
  insert into juango_store_events as e (event_id, type, user_id, result, detail)
  values (p->>'event_id', p->>'type', v_user, 'applied', p)
  on conflict (event_id) do update set user_id = excluded.user_id, result = 'applied', detail = excluded.detail
   where e.result = 'no_user';
  get diagnostics v_n = row_count;
  if v_n = 0 then return 'duplicate'; end if;

  if v_user is null then
    v_result := 'no_user';
  elsif p ? 'transfer_from' then
    -- 在另一個帳號「恢復購買」：商店買的紀錄搬過去（promo 的不動）
    update user_subscriptions set user_id = v_user, updated_at = now()
     where platform in ('app_store', 'play_store')
       and user_id in (select x::uuid from jsonb_array_elements_text(p->'transfer_from') x);
    v_result := 'applied';
  else
    insert into user_subscriptions as s (user_id, product_id, platform, kind, original_transaction_id,
                                         purchased_at, expires_at, days, status, event_at, sandbox, price, offer_code)
    values (v_user, p->>'product_id', p->>'platform', p->>'kind', p->>'transaction_id',
            coalesce((p->>'purchased_at')::timestamptz, v_at), (p->>'expires_at')::timestamptz,
            (p->>'days')::int, p->>'status', v_at,
            -- 開始記 sandbox 之前存下來、現在才認領的事件（30），一樣用交易編號認
            coalesce((p->>'sandbox')::boolean, case when p->>'platform' = 'app_store' then p->>'transaction_id' ~ '^2[0-9]{15}$' end), (p->>'price')::numeric, p->>'offer_code')
    on conflict (platform, original_transaction_id) do update set
      user_id    = excluded.user_id,
      product_id = excluded.product_id,
      -- 衝刺包的購買時間決定天數從哪裡往後加，不能被退款事件改掉
      purchased_at = case when s.kind = 'renewing' then excluded.purchased_at else s.purchased_at end,
      expires_at = excluded.expires_at,
      -- 退款之後的「到期／取消」不能把紀錄變回沒退款
      status     = case when s.status = 'refunded' and excluded.status in ('canceled', 'expired') then 'refunded'
                        else excluded.status end,
      event_at   = excluded.event_at,
      sandbox    = coalesce(excluded.sandbox, s.sandbox),
      price      = coalesce(excluded.price, s.price),   -- 取消、到期、退款的事件不一定有金額，留著原本的
      offer_code = coalesce(excluded.offer_code, s.offer_code),
      updated_at = now()
    where s.event_at is null or s.event_at <= excluded.event_at;
    get diagnostics v_n = row_count;
    v_result := case when v_n = 0 then 'stale' else 'applied' end;
  end if;

  update juango_store_events set result = v_result where event_id = p->>'event_id';
  return v_result;
end $$;

revoke all on function public.juango_store_apply(jsonb) from public, anon, authenticated;
grant execute on function public.juango_store_apply(jsonb) to service_role;
