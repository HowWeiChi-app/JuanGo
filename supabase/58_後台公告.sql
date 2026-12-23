-- 後台的「公告」分頁：發推播公告不用再開 Table Editor。搭配 functions/beta-admin（驗過後台密碼才呼叫）。
-- 要在 46_推播公告.sql 之後，可以重跑。真正送出仍由 46 的排程和 functions/push-announce 負責。
--
-- 規則寫在這裡，前端改不動：
--   新公告一律先發給開發帳號；真的有手機收到，才能發給所有人；內容建立後不能改，所以看到的就是送出的。
--
-- 標題和內容可以放 ［名稱］、［好友代碼］、［Pro到期日］、［Pro剩餘天數］，送出時換成每個人自己的。
-- 沒有那筆資料的人不會收到（沒登入、沒有 Pro、會自動續訂的人沒有到期日）。要多一種，在 juango_announce_values 的兩個地方各加一行。
-- 要在 12_訂閱.sql 之後。

-- 每支手機的這些資料。p_sample：先發給自己時，自己沒有的用範例代替，才看得到效果
create or replace function public.juango_announce_values(p_ids bigint[], p_sample boolean default false) returns table (id bigint, vals jsonb)
language sql stable security definer set search_path = public as $$
  select t.id, case when p_sample then jsonb_build_object(
      '名稱', '小捲',
      '好友代碼', '1A2B3C4D5E',
      'Pro到期日', to_char((now() + interval '7 days') at time zone 'Asia/Taipei', 'YYYY" 年 "FMMM" 月 "FMDD" 日"'),
      'Pro剩餘天數', '7') || jsonb_strip_nulls(v.x) else v.x end
    from juango_push_tokens t
    left join juango_battle_players p on p.user_id = t.user_id
    left join lateral (
      -- 商店會自動續訂的不算到期
      select greatest(gos_pro_expires_at(t.user_id), juango_pro_expires_at(t.user_id)) as ends
       where not exists (select 1 from user_subscriptions s where s.user_id = t.user_id and s.kind = 'renewing'
                            and s.platform in ('app_store', 'play_store') and s.status in ('active', 'grace') and s.expires_at > now())) e on true
    cross join lateral (select jsonb_build_object(
      '名稱', nullif(trim(p.name), ''),
      '好友代碼', upper(p.pid),
      'Pro到期日', to_char(e.ends at time zone 'Asia/Taipei', 'YYYY" 年 "FMMM" 月 "FMDD" 日"'),
      'Pro剩餘天數', ceil(extract(epoch from e.ends - now()) / 86400)::int::text) as x) v
   where t.id = any (p_ids)
$$;

create or replace function public.admin_announce_list() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'items', (select coalesce(jsonb_agg(x), '[]') from (
      select id, title, body, url, platform, versions, audience, publish_at, created_at, sent_at, sent, failed, error,
             case when error is not null then 'error'
                  when claimed_at is not null then 'sending'
                  when sent_audience = 'all' then 'sent'
                  when sent_audience is distinct from audience and publish_at > now() then 'scheduled'
                  when sent_audience is distinct from audience then 'waiting'
                  else 'previewed' end as state
        from juango_announcements where target_user is null order by id desc limit 50) x),   -- 發給單一個人的系統通知不列
    -- 收得到的手機各是哪一版；? 是沒回報版本的
    'versions', (select coalesce(jsonb_agg(x), '[]') from (
      select platform || ' ' || coalesce(version, '?') as key, platform, version, count(*) as phones
        from juango_push_tokens group by platform, version
       order by platform desc, string_to_array(trim(both '.' from regexp_replace(version, '[^0-9]+', '.', 'g')), '.')::bigint[] desc nulls last) x),
    -- 每一版的手機各有哪些資料可以帶入，算文案有 ［］ 時實際會送到幾支
    'have', (select coalesce(jsonb_agg(x), '[]') from (
      select t.platform || ' ' || coalesce(t.version, '?') as key, t.platform, f.fields, count(*) as phones
        from juango_announce_values(array(select id from juango_push_tokens)) v
        join juango_push_tokens t on t.id = v.id
       cross join lateral (select coalesce(array_agg(k order by k), '{}') as fields from jsonb_object_keys(jsonb_strip_nulls(v.vals)) k) f
       group by 1, 2, 3) x),
    -- 現在發的話會送到幾支手機
    'reach', (select jsonb_build_object(
        'dev', jsonb_build_object('ios', count(*) filter (where dev and platform = 'ios'), 'android', count(*) filter (where dev and platform = 'android')),
        'all', jsonb_build_object('ios', count(*) filter (where platform = 'ios'), 'android', count(*) filter (where platform = 'android')))
      from (select t.platform, exists (select 1 from juango_dev_testers d where d.user_id = t.user_id) as dev from juango_push_tokens t) p))
$$;

-- 新公告：馬上發給開發帳號。［］ 裡有不認得的欄位就不建立，回 null
create or replace function public.admin_announce_create(p_title text, p_body text, p_url text default null, p_platform text default 'all') returns bigint
language sql security definer set search_path = public as $$
  insert into juango_announcements (title, body, url, platform, audience)
  select p_title, p_body, p_url, p_platform, 'dev'
   where not exists (select 1 from regexp_matches(p_title || p_body, '［([^［］]*)］', 'g') m
                      where m[1] not in ('名稱', '好友代碼', 'Pro到期日', 'Pro剩餘天數'))
  returning id
$$;

-- 同一則再發給開發帳號一次（剛剛沒登入、換了手機）
create or replace function public.admin_announce_again(p_id bigint) returns text
language plpgsql security definer set search_path = public as $$
begin
  update juango_announcements
     set publish_at = now(), sent_audience = null, sent_at = null, sent = 0, failed = 0, error = null, cursor_id = 0, cursor_for = null
   where id = p_id and audience = 'dev' and sent_audience = 'dev' and claimed_at is null;
  return case when found then 'ok' else 'state' end;
end $$;

-- 發給所有人，p_at 是預約時間（不填就是現在），p_versions 只發給這些版本（不填就是全部）。兩個人同時按只有一個成功
create or replace function public.admin_announce_release(p_id bigint, p_at timestamptz default null, p_versions text[] default null) returns text
language plpgsql security definer set search_path = public as $$
begin
  update juango_announcements set audience = 'all', versions = p_versions, publish_at = greatest(coalesce(p_at, now()), now())
   where id = p_id and audience = 'dev' and sent_audience = 'dev' and claimed_at is null and sent > 0;
  if found then return 'ok'; end if;
  return case when exists (select 1 from juango_announcements where id = p_id and audience = 'dev' and sent_audience = 'dev' and sent = 0)
              then 'unseen' else 'state' end;
end $$;

-- 取消預約：時間還沒到才行。退回「只發過開發帳號」，不會重送
create or replace function public.admin_announce_cancel(p_id bigint) returns text
language plpgsql security definer set search_path = public as $$
begin
  update juango_announcements set audience = 'dev', versions = null, publish_at = now()
   where id = p_id and audience = 'all' and sent_audience = 'dev' and claimed_at is null and publish_at > now();
  return case when found then 'ok' else 'state' end;
end $$;

do $$
declare f text;
begin
  foreach f in array array['juango_announce_values(bigint[], boolean)', 'admin_announce_list()', 'admin_announce_create(text, text, text, text)', 'admin_announce_again(bigint)',
    'admin_announce_release(bigint, timestamptz, text[])', 'admin_announce_cancel(bigint)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to service_role', f);
  end loop;
end $$;
