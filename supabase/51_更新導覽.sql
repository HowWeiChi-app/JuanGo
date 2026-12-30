-- 「本次更新內容」導覽：iOS 和 Android 都從這張表讀，出新版不用重新上架就能改字、加項目。
-- App 只能讀；新增用 SQL Editor；讀不到（離線）時用 App 內建的那份。整個檔可以重跑。
--   insert into public.juango_whats_new (version, build, sort, icon, title, body, platform)
--   values ('1.1.0', 6, 100, 'gamecontroller', '標題', '說明', 'all');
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

-- 字庫戰爭停止服務（2026-12）：1.1.0 講字庫戰爭的項目不再顯示，免得從 1.0.0 升級的人看到已經沒有的功能
delete from public.juango_whats_new where version = '1.1.0' and build <= 6 and title in (
  '敵人傷害浮動與致命突襲', '教學關', '補給與遭遇', '更多內容可下載', '遊戲更新下載', '備戰畫面調整', '更多段攻擊', '裝備改版', '傷害改版', '行動條與詞條', '敵人屬性與拉條手', '戰鬥詳情與結算', '詞條提示與裝備綁定', '換季改成退階', '字庫戰爭', '字庫戰爭排行', '單字遊戲');

insert into public.juango_whats_new (version, build, sort, icon, title, body, platform) values
  ('1.0.0', 14, 8, 'text.quote', '例句重新編寫', '依單字級別與大考程度調整難度。', 'all'),
  ('1.0.0', 14, 7, 'arrow.triangle.2.circlepath', '換一句改善', '換出的句子不再重複，難度符合字級。', 'all'),
  ('1.0.0', 14, 6, 'arrow.down.circle', '線上內容更新', '單字和考古題的修正可以直接下載。', 'all'),
  ('1.0.0', 14, 5, 'flag.checkered', '對戰照段位出題', '段位越高，單字級別越高。', 'all'),
  ('1.0.0', 13, 4, 'hand.draw', '課文翻頁改版', '改善左右滑動時的停頓。', 'ios'),
  ('1.0.0', 13, 3, 'list.bullet.rectangle', '單字表置中', '修正單字表偏向一側的問題。', 'ios'),
  ('1.0.0', 13, 2, 'textformat', '頁數套用自訂字體', '課名下方的小標題與內文字體一致。', 'ios'),
  ('1.0.0', 13, 1, 'iphone', 'iPhone Duo 版面', '修正課文頁側邊露出下一頁的問題。', 'ios')
on conflict (version, build, title) do update
  set sort = excluded.sort, icon = excluded.icon, body = excluded.body, platform = excluded.platform;
