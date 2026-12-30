-- 雲端 AI 的扣次：一次可以扣好幾次（一批字有幾個字扣幾次、例句扣 3 次），AI 沒回應時退回。整個檔可以重跑。
-- 先跑這個檔，再部署 functions/ai。12_訂閱.sql 的兩個參數版 ai_take 留著，換版期間舊的 function 還會用到。
create or replace function public.ai_take(p_user uuid, p_limit int, p_cost int) returns text
language plpgsql security definer set search_path = public as $$
declare v_calls int;
begin
  if p_cost < 1 then raise exception 'p_cost must be positive'; end if;
  if not has_pro(p_user) then return 'not_pro'; end if;
  if p_cost > p_limit then return 'quota'; end if;
  insert into juango_ai_usage (user_id, month, calls) values (p_user, to_char(now() at time zone 'Asia/Taipei', 'YYYY-MM'), p_cost)
  on conflict (user_id, month) do update set calls = juango_ai_usage.calls + p_cost where juango_ai_usage.calls + p_cost <= p_limit
  returning calls into v_calls;
  return case when v_calls is null then 'quota' else 'ok' end;
end $$;
revoke all on function public.ai_take(uuid, int, int) from public, anon, authenticated;
grant execute on function public.ai_take(uuid, int, int) to service_role;

create or replace function public.ai_refund(p_user uuid, p_cost int) returns void
language sql security definer set search_path = public as $$
  update juango_ai_usage set calls = greatest(0, calls - greatest(p_cost, 0))
  where user_id = p_user and month = to_char(now() at time zone 'Asia/Taipei', 'YYYY-MM')
$$;
revoke all on function public.ai_refund(uuid, int) from public, anon, authenticated;
grant execute on function public.ai_refund(uuid, int) to service_role;
