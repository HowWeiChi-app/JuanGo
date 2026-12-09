-- App 新版檢查：Android 打開時從這張表找比目前版本新的安裝檔（之前是讀 GitHub 上的 release/latest.json）。
-- App 只能讀；新增用 SQL Editor。整個檔可以重跑。
-- 每發一版 Android，在 tools/發版.sh 印出的那一列貼去執行（安裝檔的網址要已經上傳好）：
--   insert into public.juango_app_releases (platform, version, build, notes, url)
--   values ('android', '1.1.0', 8, E'・第一項\n・第二項', 'https://github.com/…/JuanGo-1.1.0.apk');
-- 同一版號和 build 只能有一列；App 會比版號，同版號再比 build。
create table if not exists public.juango_app_releases (
  platform   text not null check (platform in ('android', 'ios')),
  version    text not null,
  build      integer not null,
  notes      text not null default '',
  url        text not null check (url like 'https://%'),
  created_at timestamptz not null default now(),
  primary key (platform, version, build)
);
alter table public.juango_app_releases enable row level security;
revoke all on public.juango_app_releases from anon, authenticated;
grant select on public.juango_app_releases to anon, authenticated;
drop policy if exists "anyone reads" on public.juango_app_releases;
create policy "anyone reads" on public.juango_app_releases for select to anon, authenticated using (true);
comment on table public.juango_app_releases is '各平台最新安裝檔（App 檢查更新用）';
