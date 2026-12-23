-- 後台處理回報時通知回報的人：有開通知的推播，沒有的由 Edge Function（beta-admin）寄信。要在 57、64、66 之後，可以重跑。
-- 只記每筆回報最近一次通知，內容不留；放在 schema「管理」，不經過 API。
create table if not exists 管理.report_replies (
  report_table text not null,
  report_id    text not null,
  kind         text not null check (kind in ('working', 'fixed', 'wontfix')),
  how          text not null check (how in ('push', 'mail')),
  at           timestamptz not null default now(),
  primary key (report_table, report_id)
);
revoke all on 管理.report_replies from public, anon, authenticated, service_role;

create or replace function public.admin_report_told(p_table text, p_id text, p_kind text, p_how text) returns void
language sql security definer set search_path = public as $$
  insert into 管理.report_replies (report_table, report_id, kind, how) values (p_table, p_id, p_kind, p_how)
  on conflict (report_table, report_id) do update set kind = excluded.kind, how = excluded.how, at = now()
$$;

-- 找得到手機就推播並記下來，回 {"how":"push"}；不行就回 {"email":…,"app":…} 讓函式寄信，沒有信箱就沒有 email。
-- 零記的回報不從捲字推播，一律寄信。沒有這筆回報回 null
create or replace function public.admin_report_notify(p_table text, p_id text, p_kind text, p_title text, p_body text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_user uuid; v_email text; v_app text := 'juango'; v_found boolean;
begin
  if p_table = 'juango_word_reports' then select user_id into v_user from juango_word_reports where id::text = p_id;
  elsif p_table = 'juango_dev_reports' then select user_id, app into v_user, v_app from juango_dev_reports where id::text = p_id;
  elsif p_table = 'contact_messages' then select email, app into v_email, v_app from contact_messages where id::text = p_id;
  else return null; end if;
  v_found := found;
  if not v_found then return null; end if;
  if v_user is not null then
    if v_app = 'juango' and admin_notify(v_user, p_title, p_body) > 0 then
      perform admin_report_told(p_table, p_id, p_kind, 'push');
      return jsonb_build_object('how', 'push');
    end if;
    select email into v_email from auth.users where id = v_user;
  end if;
  return jsonb_strip_nulls(jsonb_build_object('email', nullif(v_email, ''), 'app', v_app));
end $$;

-- 回報清單（57 的 juango_monitor_reports）加上通知過沒有
create or replace function public.admin_reports(p_limit int default 25, p_offset int default 0) returns jsonb
language sql stable security definer set search_path = public as $$
  select d || jsonb_build_object('rows', (
    select coalesce(jsonb_agg(x.r || case when t.kind is null then '{}'::jsonb else jsonb_build_object('told', jsonb_build_object('kind', t.kind, 'how', t.how, 'at', t.at)) end order by x.n), '[]')
    from jsonb_array_elements(d->'rows') with ordinality x(r, n)
    left join 管理.report_replies t on t.report_table = x.r->>'table' and t.report_id = x.r->>'id'))
  from juango_monitor_reports(p_limit, p_offset) d
$$;

do $$ declare f text; begin
  foreach f in array array['admin_report_told(text,text,text,text)', 'admin_report_notify(text,text,text,text,text)', 'admin_reports(int,int)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to service_role', f);
  end loop;
end $$;
