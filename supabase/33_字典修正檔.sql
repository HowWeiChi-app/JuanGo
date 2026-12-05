-- Android 的字典與考古題線上修正檔（android/lib/content_patch.dart 下載最新一列）。
-- App 只能讀；新增用 tools/content/發布修正.py 產生的 SQL。整個檔可以重跑。
create table if not exists public.juango_content_patch (
  version    integer primary key,
  entries    jsonb not null,
  exams      jsonb not null default '[]',
  created_at timestamptz not null default now()
);
-- 下載前的詢問視窗用
alter table public.juango_content_patch add column if not exists size integer not null default 0;
alter table public.juango_content_patch add column if not exists summary text not null default '';
alter table public.juango_content_patch enable row level security;
revoke all on public.juango_content_patch from anon, authenticated;
grant select on public.juango_content_patch to anon, authenticated;
drop policy if exists "anyone reads" on public.juango_content_patch;
create policy "anyone reads" on public.juango_content_patch for select to anon, authenticated using (true);
comment on table public.juango_content_patch is '內建字典的線上修正檔（公開唯讀）';
