-- 校板（bango）改成零記（lingo）：把各表 app 欄位的檢查換成 juango／lingo。可以重跑。
-- 已有的 bango 資料先改成 lingo（上線前這些表都沒有 bango 的資料）。
do $$
declare r record;
begin
  update public.beta_applicants set app = 'lingo' where app = 'bango';
  update public.juango_dev_reports     set app = 'lingo' where app = 'bango';
  update public.contact_messages set app = 'lingo' where app = 'bango';
  if to_regclass('public.promo_claims') is not null then update public.promo_claims set app = 'lingo' where app = 'bango'; end if;
  if to_regclass('public.promo_codes') is not null then update public.promo_codes set app = 'lingo' where app = 'bango'; end if;
  for r in select conrelid::regclass::text t, conname, pg_get_constraintdef(oid) d from pg_constraint
            where contype = 'c' and connamespace = 'public'::regnamespace and pg_get_constraintdef(oid) like '%bango%' loop
    execute format('alter table %s drop constraint %I', r.t, r.conname);
    execute format('alter table %s add constraint %I %s', r.t, r.conname, replace(r.d, 'bango', 'lingo'));
  end loop;
end $$;
