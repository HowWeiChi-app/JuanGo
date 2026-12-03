-- 沒登入時買的東西，登入並同意合併後認領到帳號。在 29_商店訂閱.sql 之後執行，可以重複執行。
-- p_anon 是 RevenueCat 的匿名 ID（隨機、只有那支手機知道）；只處理帶這個 ID、還沒有帳號的事件。
create or replace function public.juango_store_claim(p_anon text) returns int
language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  r record;
  n int := 0;
begin
  if me is null or p_anon is null or p_anon not like '$RCAnonymousID:%' or length(p_anon) < 40 then return 0; end if;
  for r in select e.detail from juango_store_events e
            where e.result = 'no_user' and e.detail->'anon' ? p_anon
            order by (e.detail->>'event_at')::timestamptz loop
    if juango_store_apply(jsonb_set(r.detail, '{users}', jsonb_build_array(me::text))) = 'applied' then n := n + 1; end if;
  end loop;
  return n;
end $$;

revoke all on function public.juango_store_claim(text) from public, anon;
grant execute on function public.juango_store_claim(text) to authenticated;
