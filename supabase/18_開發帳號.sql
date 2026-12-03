-- 開發帳號名單、舊 Android 開發版更新、開發版「回報問題」。可重跑。
-- 加入：insert into public.juango_dev_testers (user_id, note) values ('<uuid>', '名字');

insert into storage.buckets (id, name, public, file_size_limit)
values ('dev-builds', 'dev-builds', false, 52428800)
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit;

create table if not exists public.juango_dev_testers (
  user_id  uuid primary key references auth.users on delete cascade,
  note     text,
  added_at timestamptz not null default now()
);
create table if not exists public.juango_dev_builds (
  build      int primary key,
  version    text not null,
  notes      text not null default '',
  path       text not null,
  created_at timestamptz not null default now()
);
alter table public.juango_dev_testers enable row level security;
alter table public.juango_dev_builds enable row level security;

create or replace function public.is_dev_tester() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from juango_dev_testers t where t.user_id = auth.uid())
$$;
grant execute on function public.is_dev_tester() to authenticated;

create or replace function public.dev_latest() returns jsonb
language sql stable security definer set search_path = public as $$
  select case when is_dev_tester() then
    (select jsonb_build_object('build', b.build, 'version', b.version, 'notes', b.notes, 'path', b.path)
       from juango_dev_builds b order by b.build desc limit 1) end
$$;
revoke execute on function public.dev_latest() from public, anon;
grant execute on function public.dev_latest() to authenticated;

drop policy if exists "dev testers read builds" on storage.objects;
create policy "dev testers read builds" on storage.objects for select to authenticated
  using (bucket_id = 'dev-builds' and public.is_dev_tester());

-- 回報問題：只能以自己的身分新增，App 讀不到；每人每天 20 則，180 天後刪除
create table if not exists public.juango_dev_reports (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users on delete cascade default auth.uid(),
  app        text not null default 'juango' check (app in ('juango', 'lingo')),
  platform   text not null check (platform in ('ios', 'android')),
  version    text not null default '',
  build      text not null default '',
  device     text not null default '' check (char_length(device) <= 200),
  message    text not null check (char_length(message) between 1 and 4000),
  log        text not null default '' check (char_length(log) <= 250000),
  created_at timestamptz not null default now()
);
create index if not exists dev_reports_created on public.juango_dev_reports (created_at desc);
alter table public.juango_dev_reports enable row level security;
drop policy if exists "send own report" on public.juango_dev_reports;
create policy "send own report" on public.juango_dev_reports for insert to authenticated with check (user_id = auth.uid());
grant insert on public.juango_dev_reports to authenticated;

create or replace function public.dev_reports_limit() returns trigger
language plpgsql volatile security definer set search_path = public as $$
begin
  if (select count(*) from juango_dev_reports where user_id = new.user_id and created_at > now() - interval '1 day') >= 20 then
    raise exception 'dev_reports_limit: 20 reports a day' using errcode = 'P0001';
  end if;
  new.created_at := now();
  return new;
end $$;
drop trigger if exists dev_reports_limit on public.juango_dev_reports;
create trigger dev_reports_limit before insert on public.juango_dev_reports
  for each row execute function public.dev_reports_limit();

create extension if not exists pg_cron;
select cron.unschedule('dev-reports-cleanup') where exists (select 1 from cron.job where jobname = 'dev-reports-cleanup');
select cron.schedule('dev-reports-cleanup', '23 4 * * *', $$delete from public.juango_dev_reports where created_at < now() - interval '180 days'$$);
