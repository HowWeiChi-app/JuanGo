-- 給開發者自己的推播：新申請、回報這些要處理的事送到捲字 Adm，沒送到才寄信（functions/_shared/tell.ts）。
-- 和使用者的 juango_push_tokens 分開，公告不會送到這裡、這裡的也不會送給使用者。要在 63 之後，可以重跑。
create table if not exists public.juango_admin_phones (
  token      text primary key,
  device     text not null unique,        -- 綁定的裝置公鑰；不在 ADMIN_DEVICE_KEYS 裡了就不再送
  sandbox    boolean not null default false,
  updated_at timestamptz not null default now()
);
alter table public.juango_admin_phones enable row level security;
revoke all on public.juango_admin_phones from public, anon, authenticated;
comment on table public.juango_admin_phones is '[捲字] 開發者收後台通知的手機';

-- p_token 是 null 就取消（在系統設定關掉通知）
create or replace function public.admin_phone_save(p_device text, p_token text, p_sandbox boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from juango_admin_phones where device = p_device or token = p_token;
  if p_token is not null then insert into juango_admin_phones (token, device, sandbox) values (p_token, p_device, coalesce(p_sandbox, false)); end if;
end $$;

create or replace function public.admin_phones() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('token', token, 'device', device, 'sandbox', sandbox)), '[]') from juango_admin_phones
$$;

create or replace function public.admin_phone_drop(p_token text) returns void
language sql security definer set search_path = public as $$ delete from juango_admin_phones where token = p_token $$;

revoke all on function public.admin_phone_save(text, text, boolean), public.admin_phones(), public.admin_phone_drop(text) from public, anon, authenticated;
grant execute on function public.admin_phone_save(text, text, boolean), public.admin_phones(), public.admin_phone_drop(text) to service_role;
