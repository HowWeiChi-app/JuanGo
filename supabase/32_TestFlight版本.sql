-- TestFlight 的新版提醒：Apple 沒有公開管道查 TestFlight 最新版號，所以每次上傳後在這裡加一列。
-- App 只能讀；新增用 SQL Editor。整個檔可以重跑。
--   insert into public.juango_testflight (build, version, notes) values (9, '1.0.0', E'・第一項\n・第二項');
create table if not exists public.juango_testflight (
  build      integer primary key,
  version    text not null,
  notes      text not null default '',
  created_at timestamptz not null default now()
);
alter table public.juango_testflight enable row level security;
revoke all on public.juango_testflight from anon, authenticated;
grant select on public.juango_testflight to anon, authenticated;
drop policy if exists "anyone reads" on public.juango_testflight;
create policy "anyone reads" on public.juango_testflight for select to anon, authenticated using (true);
comment on table public.juango_testflight is 'TestFlight 最新版號與更新項目（App 用來提醒測試者更新）';
