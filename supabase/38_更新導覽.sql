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

insert into public.juango_whats_new (version, build, sort, icon, title, body, platform) values
  ('1.1.0', 6, 30, 'bolt.trianglebadge.exclamationmark', '敵人傷害浮動與致命突襲', '敵人每一下傷害在範圍內抽取；新詞條「致命突襲」讓敵人可能暴擊。', 'all'),
  ('1.1.0', 5, 24, 'graduationcap', '教學關', '第一次玩字庫戰爭會先走一場教學，每樣新東西第一次遇到都有說明；對局裡也能隨時看玩法。', 'all'),
  ('1.1.0', 5, 23, 'arrow.triangle.2.circlepath', '補給與遭遇', '補給三選一同時拿角色和裝備；遭遇事件新增野外休息、路邊拾荒，戰鬥敵人可點擊看各波屬性。', 'all'),
  ('1.1.0', 5, 22, 'square.and.arrow.down', '更多內容可下載', '裝備、投資策略與戰鬥數值日後可直接線上更新。', 'all'),
  ('1.1.0', 4, 21, 'arrow.down.circle', '遊戲更新下載', '字庫戰爭有新數值時會詢問，下載完才能玩。', 'all'),
  ('1.1.0', 4, 20, 'hand.tap', '備戰畫面調整', '裝備列可左右捲動，旁邊直接購買裝備。', 'all'),
  ('1.1.0', 4, 19, 'burst', '更多段攻擊', '一次出手打 6 到 8 段。', 'all'),
  ('1.1.0', 3, 18, 'backpack', '裝備改版', '每個角色三件，拖到角色上裝備；新增疊層裝備和詞性徽章。', 'all'),
  ('1.1.0', 3, 17, 'burst', '傷害改版', '多段攻擊、幸運與暴擊，各羈絆打不同傷害，魔王分擔給小怪。', 'all'),
  ('1.1.0', 3, 16, 'forward', '行動條與詞條', '延後和提前在行動條標示；每一階都有詞條。', 'all'),
  ('1.1.0', 2, 15, 'arrow.left.arrow.right', '敵人屬性與拉條手', '打中弱點讓敵人延後，有些單字能拉隊友提前行動。', 'all'),
  ('1.1.0', 2, 14, 'list.bullet.clipboard', '戰鬥詳情與結算', '戰鬥中可看陣容和傷害分布，打完看金幣明細。', 'all'),
  ('1.1.0', 2, 13, 'exclamationmark.triangle', '詞條提示與裝備綁定', '開局列出詞條；J5 起裝備綁定角色。', 'all'),
  ('1.1.0', 2, 12, 'calendar', '換季改成退階', '換季退三個大階，不再歸零。', 'all'),
  ('1.1.0', 1, 11, 'gamecontroller', '字庫戰爭', '招募單字組隊闖關，回合制，免費版每天 1 場。', 'all'),
  ('1.1.0', 1, 10, 'list.number', '字庫戰爭排行', '每四個月一季，可以看本季和上季排名。', 'all'),
  ('1.1.0', 1, 9, 'rectangle.stack', '單字遊戲', '單字對戰和字庫戰爭放在首頁同一區。', 'all'),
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
