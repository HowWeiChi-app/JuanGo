-- 官網聯絡表單（/contact/），搭配 functions/contact-send。在 21_測試版下載.sql 之後執行（沿用它的 beta_rate_hit）；可以重複執行。Supabase → SQL Editor。
-- 只有 Edge Function（service role）讀寫：表開 RLS 但不開 policy，函式只授權給 service_role。訊息到 Table Editor › contact_messages 看。
begin;

create table if not exists public.contact_messages (
  id         uuid primary key default gen_random_uuid(),
  topic      text not null check (topic in ('bug','idea','account','billing','news','other')),
  app        text not null check (app in ('juango','lingo','web','other')),
  message    text not null check (char_length(message) between 5 and 1000),
  nickname   text not null check (char_length(nickname) between 1 and 20),
  email      text not null check (char_length(email) <= 254 and email = lower(email)),
  ip_hash    text,                                  -- 送出時的 IP（加鹽雜湊，不存原本的 IP）
  created_at timestamptz not null default now()
);
alter table public.contact_messages add column if not exists done_at timestamptz;   -- 後台標的「已處理」
create index if not exists contact_messages_created on public.contact_messages (created_at);
alter table public.contact_messages enable row level security;
revoke all on public.contact_messages from anon, authenticated;

-- 存一則訊息，順便清掉超過一年的（隱私權政策寫的保存期限）
create or replace function public.contact_send(p_topic text, p_app text, p_message text, p_nickname text, p_email text, p_ip_hash text) returns text
language plpgsql security definer set search_path = public as $$
begin
  delete from contact_messages where created_at < now() - interval '1 year';
  insert into contact_messages (topic, app, message, nickname, email, ip_hash)
  values (p_topic, p_app, p_message, p_nickname, lower(p_email), p_ip_hash);
  return 'ok';
end $$;

revoke all on function public.contact_send(text, text, text, text, text, text) from public, anon, authenticated;
grant execute on function public.contact_send(text, text, text, text, text, text) to service_role;

-- 沒有新訊息時也照樣清掉過期的（每天一次）
create extension if not exists pg_cron;
select cron.unschedule('contact-cleanup') where exists (select 1 from cron.job where jobname = 'contact-cleanup');
select cron.schedule('contact-cleanup', '23 19 * * *',
  $$delete from public.contact_messages where created_at < now() - interval '1 year'$$);

commit;
