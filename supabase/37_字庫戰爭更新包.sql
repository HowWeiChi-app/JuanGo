-- Android 字庫戰爭的線上更新包（android/lib/wordwar/ww_update.dart 下載最新一列；iPhone 版走 CloudKit "word-war"）。
-- data 的格式同 ios WWBalance.Pack（version、rules、balance、content，鍵都可省略）。App 只能讀。整個檔可以重跑。
create table if not exists public.juango_wordwar_pack (
  version    integer primary key,
  data       jsonb not null,
  size       integer not null default 0,
  summary    text not null default '',
  created_at timestamptz not null default now()
);
alter table public.juango_wordwar_pack enable row level security;
revoke all on public.juango_wordwar_pack from anon, authenticated;
grant select on public.juango_wordwar_pack to anon, authenticated;
drop policy if exists "anyone reads" on public.juango_wordwar_pack;
create policy "anyone reads" on public.juango_wordwar_pack for select to anon, authenticated using (true);
