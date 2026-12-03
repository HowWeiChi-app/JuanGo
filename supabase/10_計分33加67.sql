-- DC-416473F0：單字對戰每題計分改成「正確分 33 ＋ 速度分最多 67」（原本 25 ＋ 75），
-- 速度分分三段：0.4–1.0 秒等速扣、1.0–3.5 秒越扣越多、3.5–10 秒等速扣到 0。
-- 不用重跑 07_排位賽.sql（重跑要再依序跑好幾個檔）：這裡只更新規則的 points 和 battle_points()。
-- 在 Supabase SQL Editor 執行一次即可；重複執行結果一樣。已經打完的場次分數不會變。
-- battle_points() 的內容要和 07_排位賽.sql 裡的一樣。
update public.juango_battle_rules
set rules = jsonb_set(rules, '{points}',
  '{"correct": 33, "speed": 67, "min_ms": 400, "knee_ms": 1000, "knee": 65.2, "steep_ms": 3500, "steep": 51.5}'::jsonb)
where id = 1;

create or replace function public.battle_points(ms int, right_answer boolean) returns int
language plpgsql stable set search_path = public as $$
declare
  p jsonb := battle_rules()->'points';
  lim numeric := (battle_rules()->>'round_ms')::numeric;
  t0 numeric := (p->>'min_ms')::numeric;
  t1 numeric := coalesce((p->>'knee_ms')::numeric, t0);
  t2 numeric := coalesce((p->>'steep_ms')::numeric, t0);
  s0 numeric := (p->>'speed')::numeric;
  s1 numeric := coalesce((p->>'knee')::numeric, s0);
  s2 numeric := coalesce((p->>'steep')::numeric, s0);
  t numeric := least(greatest(ms, 0), lim);
  a numeric; c numeric; u numeric; v numeric;
begin
  if not right_answer then return 0; end if;
  if ms < t0 then return (p->>'correct')::int; end if;
  if t <= t1 then
    v := s0 - (s0 - s1) * (t - t0) / nullif(t1 - t0, 0);
  elsif t <= t2 then
    a := (s0 - s1) / nullif(t1 - t0, 0);
    u := t - t1;
    c := (s1 - s2 - a * (t2 - t1)) / ((t2 - t1) ^ 2);
    v := s1 - a * u - c * u * u;
  else
    v := s2 * (lim - t) / nullif(lim - t2, 0);
  end if;
  return floor((p->>'correct')::numeric + greatest(coalesce(v, s0), 0) + 0.5)::int;
end $$;

-- 確認：應該依序看到 33, 100, 98, 94, 88, 85, 73, 57, 33, 0
select x.label, public.battle_points(x.ms, x.ok) as pts
from (values ('0.3 秒', 300, true), ('0.4 秒', 400, true), ('1 秒', 1000, true), ('2 秒', 2000, true),
             ('3 秒', 3000, true), ('3.5 秒', 3500, true), ('5 秒', 5000, true), ('7 秒', 7000, true),
             ('10 秒', 10000, true), ('答錯', 1000, false)) as x(label, ms, ok);
