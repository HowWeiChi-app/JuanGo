-- 後台處理回報、課本投稿、分享活動駁回和名稱檢舉時通知對方：有開通知的推播，沒有的由 Edge Function（beta-admin）寄信。要在 56、57、64、66 之後，可以重跑。
-- 只記每筆回報最近一次通知，內容不留；放在 schema「管理」，不經過 API。
create table if not exists 管理.report_replies (
  report_table text not null,
  report_id    text not null,
  kind         text not null,
  how          text not null check (how in ('push', 'mail')),
  at           timestamptz not null default now(),
  primary key (report_table, report_id)
);
-- 之前建好的表條件比較少，重跑也要換成現在的。approved、rejected 是投稿和活動申請
alter table 管理.report_replies drop constraint if exists report_replies_kind_check;
alter table 管理.report_replies add constraint report_replies_kind_check check (kind in ('working', 'fixed', 'wontfix', 'approved', 'rejected'));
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
  -- 投稿和活動申請：狀態要和通知的內容一致，收回或又改過的不送
  elsif p_table = 'juango_book_submissions' then select user_id into v_user from juango_book_submissions where id::text = p_id and status = p_kind;
  elsif p_table = 'promo_claims' then select email, app into v_email, v_app from promo_claims where id::text = p_id and status = p_kind;
  -- 名稱檢舉：p_id 是檢舉的人，一人一則
  elsif p_table = 'juango_nickname_reports' then select reporter into v_user from juango_nickname_reports where reporter::text = p_id limit 1;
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
    select coalesce(jsonb_agg(x.r || jsonb_strip_nulls(jsonb_build_object(
        -- 課本單字的回報（49 的 book_report）：哪一課，整課的回報沒有單字，標題用課名
        'book_id', substring(s.ref from '^book:(\d+)$')::bigint,
        'title', case when s.ref like 'book:%' and x.r->>'title' is null then concat_ws(' ', x.r#>>'{snapshot,publisher}', x.r#>>'{snapshot,book}', x.r#>>'{snapshot,lesson}') end,
        'detail', s.message, 'email', coalesce(a.email, s.email), 'pid', upper(p.pid))) || case when t.kind is null then '{}'::jsonb else jsonb_build_object('told', jsonb_build_object('kind', t.kind, 'how', t.how, 'at', t.at)) end order by x.n), '[]')
    from jsonb_array_elements(d->'rows') with ordinality x(r, n)
    left join 管理.report_replies t on t.report_table = x.r->>'table' and t.report_id = x.r->>'id'
    -- 是誰回報的，和沒有截短的全文。Email 只給看得到使用者資料的人（admin-monitor 會拿掉）
    left join lateral (
      select w.user_id, null::text as message, null::text as email, w.exam_ref as ref from juango_word_reports w where x.r->>'table' = 'juango_word_reports' and w.id::text = x.r->>'id'
      union all select d.user_id, d.message, null, null from juango_dev_reports d where x.r->>'table' = 'juango_dev_reports' and d.id::text = x.r->>'id'
      union all select (select u.id from auth.users u where lower(u.email) = lower(c.email) limit 1), c.message, c.email, null
        from contact_messages c where x.r->>'table' = 'contact_messages' and c.id::text = x.r->>'id') s on true
    left join auth.users a on a.id = s.user_id
    left join juango_battle_players p on p.user_id = s.user_id))
  from juango_monitor_reports(p_limit, p_offset) d
$$;

-- 清單的每一筆加上最近一次通知
create or replace function 管理.with_told(p_rows jsonb, p_table text) returns jsonb
language sql stable set search_path = public as $$
  select coalesce(jsonb_agg(x.r || case when t.kind is null then '{}'::jsonb else jsonb_build_object('told', jsonb_build_object('kind', t.kind, 'how', t.how, 'at', t.at)) end order by x.n), '[]')
  from jsonb_array_elements(p_rows) with ordinality x(r, n)
  left join 管理.report_replies t on t.report_table = p_table and t.report_id = x.r->>'id'
$$;
revoke all on function 管理.with_told(jsonb, text) from public, anon, authenticated, service_role;

-- 待處理的名稱檢舉是誰檢舉的（最多 50 人）。處理完就結案，要在那之前叫
create or replace function public.admin_name_reporters(p_text text) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(r.reporter), '[]') from (
    select distinct reporter from juango_nickname_reports where nickname = p_text and status in ('pending', 'locked') and reporter is not null limit 50) r
$$;

-- 審核清單（56 的 admin_review_list）加上投稿和活動申請通知過沒有
create or replace function public.admin_reviews() returns jsonb
language sql stable security definer set search_path = public as $$
  select d || jsonb_build_object('books', 管理.with_told(d->'books', 'juango_book_submissions'), 'promo', 管理.with_told(d->'promo', 'promo_claims')) from admin_review_list() d
$$;

do $$ declare f text; begin
  foreach f in array array['admin_name_reporters(text)', 'admin_reviews()', 'admin_report_told(text,text,text,text)', 'admin_report_notify(text,text,text,text,text)', 'admin_reports(int,int)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to service_role', f);
  end loop;
end $$;
