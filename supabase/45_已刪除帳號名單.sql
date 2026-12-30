-- 已刪除帳號名單：帳號被刪除時留一筆「id 和 Email 雜湊」，讓 Mac 上永久保留的加密備份知道要清掉誰。
-- 只存 user id 與 Email 的 SHA-256 雜湊，不存 Email 明文、不存其他個資。
-- 可以重複執行。執行前請先看過；這會改到正式資料庫。
-- 在 25_刪帳號清資料.sql 之後執行。

create table if not exists public.deleted_accounts (
  user_id    uuid primary key,
  email_hash text,                       -- sha256(lower(email))，沒有 Email 的帳號為 null
  deleted_at timestamptz not null default now()
);
alter table public.deleted_accounts enable row level security;
revoke all on public.deleted_accounts from anon, authenticated;

-- 帳號刪除之前記一筆。獨立的觸發器，不動 25 的 account_cleanup；失敗只警告，不擋使用者刪帳號
create or replace function public.account_tombstone() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  begin
    insert into deleted_accounts (user_id, email_hash)
    values (old.id, case when old.email is not null
                         then encode(sha256(convert_to(lower(old.email), 'UTF8')), 'hex') end)
    on conflict do nothing;
  exception when others then
    raise warning 'account_tombstone: %', sqlerrm;
  end;
  return old;
end $$;
revoke all on function public.account_tombstone() from public, anon, authenticated;

drop trigger if exists juango_tombstone on auth.users;
create trigger juango_tombstone before delete on auth.users
  for each row execute function public.account_tombstone();

-- 備份用的唯讀帳號要能讀這張表（GitHub 每天備份時一起加密放出來）
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'backup_reader') then
    grant select on public.deleted_accounts to backup_reader;
    -- 開了 RLS 就必須有 policy，否則唯讀帳號讀到 0 列
    drop policy if exists backup_reader_read on public.deleted_accounts;
    create policy backup_reader_read on public.deleted_accounts for select to backup_reader using (true);
  end if;
end $$;
