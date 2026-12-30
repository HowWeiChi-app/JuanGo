-- 後台（捲字 Adm）「系統設定」：自動處理的開關、每日上限、AI 額度。改了馬上生效，不用重新部署。要在 20 之後、50 的 ai_limits 之前，可以重跑。
-- 只存改過的；沒改過的用下面的預設值。放在 schema「管理」，不經過 API。開關是 0／1。
create table if not exists 管理.adm_settings (
  key        text primary key,
  value      int not null,
  updated_at timestamptz not null default now()
);
revoke all on 管理.adm_settings from public, anon, authenticated, service_role;

create or replace function 管理.adm_setting_list() returns table (key text, def int, min int, max int)
language sql immutable as $$
  values ('auto_pro', 1, 0, 1), ('auto_pro_daily', 20, 0, 200),      -- 測試申請自動贈送 Pro
         ('auto_play', 1, 0, 1), ('auto_play_daily', 50, 0, 200),    -- Android 安裝信自動寄送
         ('ai_books', 1, 0, 1), ('ai_promo', 1, 0, 1), ('name_scan', 1, 0, 1),
         ('ai_on', 1, 0, 1),                                         -- 使用者的 AI 功能總開關（50 的 ai_reserve、ai_analysis_reserve）
         ('notice_reports', 1, 0, 1),                                -- 新回報通知
         ('ai_day', 100, 0, 1000), ('ai_week', 500, 0, 5000)         -- 每位 Pro 使用者的 AI 查詢次數（換算成花費上限）
$$;
revoke all on function 管理.adm_setting_list() from public, anon, authenticated;

create or replace function public.adm_setting(p_key text) returns int
language sql stable security definer set search_path = public as $$
  select coalesce(s.value, l.def) from 管理.adm_setting_list() l left join 管理.adm_settings s using (key) where l.key = p_key
$$;

create or replace function public.adm_settings() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_object_agg(l.key, jsonb_build_object('value', coalesce(s.value, l.def), 'def', l.def, 'min', l.min, 'max', l.max))
  from 管理.adm_setting_list() l left join 管理.adm_settings s using (key)
$$;

-- 沒有這個設定或超出範圍回 false
create or replace function public.adm_setting_save(p_key text, p_value int) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from 管理.adm_setting_list() l where l.key = p_key and p_value between l.min and l.max) then return false; end if;
  insert into 管理.adm_settings (key, value) values (p_key, p_value)
  on conflict (key) do update set value = excluded.value, updated_at = now();
  return true;
end $$;

do $$ declare f text; begin
  foreach f in array array['adm_setting(text)', 'adm_settings()', 'adm_setting_save(text,int)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to service_role', f);
  end loop;
end $$;
