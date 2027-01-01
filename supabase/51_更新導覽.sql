-- 「本次更新內容」導覽：iOS 和 Android 都從這張表讀，出新版不用重新上架就能改字、加項目。
-- App 只能讀；新增用 SQL Editor；讀不到（離線）就不跳導覽。整個檔可以重跑。
--   insert into public.juango_whats_new (version, build, sort, icon, title, body, platform)
--   values ('1.2.0', 1, 100, 'gamecontroller', '標題', '說明', 'all');
-- icon 用 SF Symbols 的名字（Android 對照成自己的圖示，對不到就用預設）；
-- sort 越大越前面；platform：all / ios / android。
create table if not exists public.juango_whats_new (
  version    text not null,
  build      integer not null,
  sort       integer not null default 0,
  icon       text not null default 'sparkles',
  title      text not null,
  body       text not null default '',
  platform   text not null default 'all' check (platform in ('all', 'ios', 'android')),
  created_at timestamptz not null default now(),
  primary key (version, build, title)
);
alter table public.juango_whats_new enable row level security;
revoke all on public.juango_whats_new from anon, authenticated;
grant select on public.juango_whats_new to anon, authenticated;
drop policy if exists "anyone reads" on public.juango_whats_new;
create policy "anyone reads" on public.juango_whats_new for select to anon, authenticated using (true);
comment on table public.juango_whats_new is '更新後的「本次更新內容」導覽項目（iOS、Android 共用）';
