-- Claude API 的儲值餘額（捲字 Adm「API 餘額」）。Anthropic 沒有查餘額的 API：管理員填餘額或儲值金額，這裡減掉之後的花費。
-- 花費由 functions/_shared/ai-cost.ts 在每次拿到回應後記（微美元），包含錯因分析、自動審核和名稱掃描。
-- 和使用者的額度（50_AI額度.sql）分開：額度會退，Anthropic 照樣收錢，所以這本帳只加不減。要在 66 之後，可以重跑。
create table if not exists 管理.ai_ledger (
  day     date   not null,   -- 台灣日期
  source  text   not null,   -- words、analysis、review、names
  calls   int    not null default 0,
  micros  bigint not null default 0,
  primary key (day, source)
);
-- 只有一列。剩下＝micros −（到現在的總花費 − since）；since 是填餘額那時的總花費
create table if not exists 管理.ai_credit (
  id      boolean primary key default true check (id),
  micros  bigint,
  since   bigint not null default 0,
  set_at  timestamptz,
  out_at  timestamptz       -- Anthropic 回過「餘額不足」；之後有一次成功就清掉
);
insert into 管理.ai_credit default values on conflict do nothing;
revoke all on 管理.ai_ledger, 管理.ai_credit from public, anon, authenticated, service_role;

create or replace function public.ai_spent(p_source text, p_micros bigint) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_micros is null or p_micros < 0 or coalesce(p_source, '') = '' then raise exception 'ai_spent: bad input'; end if;
  insert into 管理.ai_ledger as l (day, source, calls, micros) values ((now() at time zone 'Asia/Taipei')::date, p_source, 1, p_micros)
  on conflict (day, source) do update set calls = l.calls + 1, micros = l.micros + excluded.micros;
  update 管理.ai_credit set out_at = null where out_at is not null;
end $$;

create or replace function public.ai_credit_out() returns void
language sql security definer set search_path = public as $$
  update 管理.ai_credit set out_at = now() where out_at is null
$$;

create or replace function public.ai_credit() returns jsonb
language sql stable security definer set search_path = public as $$
  with t as (select (now() at time zone 'Asia/Taipei')::date as today),
  s as (select coalesce(sum(l.micros), 0)::bigint as total,
               coalesce(sum(l.micros) filter (where l.day = t.today), 0)::bigint as today,
               coalesce(sum(l.micros) filter (where l.day > t.today - 7), 0)::bigint as week,
               coalesce(sum(l.micros) filter (where l.day > t.today - 30), 0)::bigint as month
        from t left join 管理.ai_ledger l on true)
  select jsonb_build_object('left', c.micros - (s.total - c.since), 'set_at', c.set_at, 'out_at', c.out_at,
    'today', s.today, 'week', s.week, 'month', s.month,
    'since', (select min(day) from 管理.ai_ledger),
    'sources', coalesce((select jsonb_agg(jsonb_build_object('source', x.source, 'calls', x.calls, 'micros', x.micros) order by x.micros desc, x.source)
      from (select l.source, sum(l.calls) as calls, sum(l.micros) as micros from 管理.ai_ledger l, t where l.day > t.today - 30 group by l.source) x), '[]'::jsonb))
  from 管理.ai_credit c, s
$$;

-- p_add：加一筆儲值；不然就把餘額改成 p_micros。超出範圍，或還沒填過餘額就加儲值，回 false
create or replace function public.ai_credit_set(p_micros bigint, p_add boolean) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  if p_micros is null or p_add is null or p_micros < (case when p_add then 1 else 0 end) or p_micros > 10000000000 then return false; end if;
  if p_add then
    update 管理.ai_credit set micros = micros + p_micros, set_at = now(), out_at = null where micros is not null;
  else
    update 管理.ai_credit set micros = p_micros, since = (select coalesce(sum(l.micros), 0) from 管理.ai_ledger l), set_at = now(), out_at = null where id;   -- 正式環境不准沒有 where 的 update
  end if;
  return found;
end $$;

do $$ declare f text; begin
  foreach f in array array['ai_spent(text,bigint)', 'ai_credit_out()', 'ai_credit()', 'ai_credit_set(bigint,boolean)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to service_role', f);
  end loop;
end $$;
