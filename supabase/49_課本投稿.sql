-- 課本單字投稿：學生把自己整理的課本單字（英文、詞性、中文）送出，審核通過後大家都能加入。
-- 只收單字本身和書名、課次，不收照片、課文和例句。要在 20_資料庫整理.sql（建立「管理」）之後，可以重跑。
--
-- 怎麼審核（SQL Editor）：
--   待審的在 管理.課本投稿，單字在 "單字" 那一欄。
--   select 管理.核准投稿(12);
--   select 管理.退回投稿(12, '第 3 課的單字不完整');   -- 原因會顯示給投稿的人
-- 已經公開的也可以用 退回投稿 下架。
--
-- 投稿的人可以改了再送：還沒公開的直接改原本那一份；已公開的另存一份修訂（replaces 指向原本的），
-- 通過後才蓋回原本那一課，編號不變。課本名稱從 juango_book_catalog 選，App 每次都來拿，改了不用更新 App。

create table if not exists public.juango_book_submissions (
  id          bigint generated always as identity primary key,
  user_id     uuid references auth.users on delete set null,   -- 刪帳號後核准的單字留著，但不再連到這個人
  publisher   text not null default '' check (char_length(publisher) <= 20),
  book        text not null check (char_length(book) between 1 and 40),
  lesson      text not null check (char_length(lesson) between 1 and 40),
  words       jsonb not null,
  word_count  int not null,
  status      text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  note        text not null default '',
  created_at  timestamptz not null default now(),
  reviewed_at timestamptz
);
create index if not exists juango_book_submissions_status on public.juango_book_submissions (status, book, lesson);
create index if not exists juango_book_submissions_user on public.juango_book_submissions (user_id);
alter table public.juango_book_submissions enable row level security;
revoke all on public.juango_book_submissions from public, anon, authenticated;
comment on table public.juango_book_submissions is '[捲字] 學生投稿的課本單字，核准後才公開';

-- ------------------------------------------------------------------ 課本列表
-- 投稿時選出版社和書名。要增加、改名、停用，在 Adm 的「資料」改這張表就好
create table if not exists public.juango_book_catalog (
  id         bigint generated always as identity primary key,
  publisher  text not null check (char_length(publisher) between 1 and 20),
  book       text not null check (char_length(book) between 1 and 40),
  lessons    int not null default 9 check (lessons between 1 and 30),   -- 有幾課，投稿時選 L1～這個數字
  sort       int not null default 1000,                                 -- 小的在前；新增的沒填就排最後
  active     boolean not null default true,                             -- 關掉就選不到，已公開的不受影響
  updated_at timestamptz not null default now(),
  unique (publisher, book)
);
alter table public.juango_book_catalog enable row level security;
revoke all on public.juango_book_catalog from public, anon, authenticated;
comment on table public.juango_book_catalog is '[捲字] 投稿時可以選的課本';
-- 國家教育研究院「112 學年度第 1 學期高級中等學校教科用書審查通過清單」普通型高中英文。課數沒有官方資料，先給寬一點
do $$ begin
  if not exists (select 1 from juango_book_catalog) then
    insert into juango_book_catalog (publisher, book, sort)
    select p, '高中英文 ' || n, i * 100 + n from unnest(array['三民書局', '翰林出版', '龍騰文化']) with ordinality x(p, i), generate_series(1, 5) n
    union all select '三民書局', '高中英文 1（乙版）', 110
    order by 3;
  end if;
end $$;

alter table public.juango_book_submissions add column if not exists catalog_id bigint references public.juango_book_catalog on delete set null;
alter table public.juango_book_submissions add column if not exists lesson_no int;                      -- 排序用，看不出第幾課就沒有
alter table public.juango_book_submissions add column if not exists replaces bigint references public.juango_book_submissions on delete cascade;
alter table public.juango_book_submissions add column if not exists rev int not null default 1;         -- 內容每改一次加一
alter table public.juango_book_submissions add column if not exists base_rev int;                       -- 修訂是照原本那一課的第幾版改的
alter table public.juango_book_submissions add column if not exists sent_at timestamptz not null default now();   -- 最近一次送審
update public.juango_book_submissions set sent_at = created_at where rev = 1 and replaces is null and sent_at > created_at and status <> 'pending';
create unique index if not exists juango_book_submissions_open on public.juango_book_submissions (replaces) where status <> 'approved';

create schema if not exists 管理;
-- 國字數字換成阿拉伯數字：第三冊 → 第3冊、十二 → 12
create or replace function 管理.digits(p text) returns text
language plpgsql immutable as $$
declare r text := normalize(coalesce(p, ''), nfkc); m text; n int;
begin
  loop
    m := substring(r from '[一二三四五六七八九十]+'); exit when m is null;
    n := case when m like '%十%' then
           coalesce(nullif(strpos('一二三四五六七八九', nullif(split_part(m, '十', 1), '')), 0), 1) * 10
           + coalesce(strpos('一二三四五六七八九', nullif(split_part(m, '十', 2), '')), 0)
         else strpos('一二三四五六七八九', left(m, 1)) end;
    r := overlay(r placing n::text from strpos(r, m) for char_length(m));
  end loop;
  return r;
end $$;
-- 比對書名用：「龍騰 B5」「普高英文五」「高中英文 第5冊」都變成 5
create or replace function 管理.book_key(p_book text, p_publisher text default '') returns text
language sql immutable as $$
  select regexp_replace(regexp_replace(k, '文化|書局|出版社|出版', '', 'g'), '^(book|b|vol|v)(?=[0-9])', '')
  from (select regexp_replace(regexp_replace(lower(管理.digits(replace(p_book, left(p_publisher, 2), ''))), '[^a-z0-9一-龥]', '', 'g'),
          '普通型高級中等學校|普通型高中|普通高中|普高|高中|英語文|英文|英語|課本|第|冊', '', 'g') k) x
$$;
-- 第幾課：L9、Lesson 9、第九課、Unit 9 Fake News 都是 9
create or replace function 管理.lesson_no(p text) returns int
language sql immutable as $$
  select nullif(substring(lower(管理.digits(p)) from '^\s*(?:lesson|unit|l|u|第)?\s*\.?\s*([0-9]{1,2})(?![0-9])')::int, 0)
$$;
-- 對到列表就用列表的名稱；對不到照原樣。名稱以外的課次（例如「L5 Fake News」）不動
create or replace function 管理.book_place(p_catalog bigint, p_publisher text, p_book text, p_lesson text,
  out catalog_id bigint, out publisher text, out book text, out lesson text, out lesson_no int)
language plpgsql stable set search_path = public as $$
declare c juango_book_catalog; n int; v_id bigint;
begin
  publisher := trim(regexp_replace(coalesce(p_publisher, ''), '\s+', ' ', 'g'));
  book := trim(regexp_replace(coalesce(p_book, ''), '\s+', ' ', 'g'));
  lesson := trim(regexp_replace(coalesce(p_lesson, ''), '\s+', ' ', 'g'));
  lesson_no := 管理.lesson_no(lesson);
  if p_catalog is not null then
    select * into c from juango_book_catalog x where x.id = p_catalog and x.active;
    if not found then raise exception '課本列表已更新，請重新選擇課本'; end if;
  else
    -- 舊版 App 用打字的：出版社寫在哪一欄都可以，只對到一本才算
    select count(*), min(x.id) into n, v_id from juango_book_catalog x
     where x.active and strpos(book_place.publisher || book_place.book, left(x.publisher, 2)) > 0
       and 管理.book_key(book_place.book, x.publisher) = 管理.book_key(x.book, x.publisher);
    if n = 1 then select * into c from juango_book_catalog x where x.id = v_id; end if;
  end if;
  if c.id is null then return; end if;
  catalog_id := c.id; publisher := c.publisher; book := c.book;
  if lower(管理.digits(lesson)) ~ '^\s*(lesson|unit|l|u|第)?\s*\.?\s*[0-9]{1,2}\s*(課|單元)?$' and lesson_no is not null then lesson := 'L' || lesson_no; end if;
end $$;
-- 之前投稿的：只補編號，名稱不動
update public.juango_book_submissions b set catalog_id = x.catalog_id, lesson_no = x.lesson_no
  from (select s.id, p.* from public.juango_book_submissions s, 管理.book_place(null, s.publisher, s.book, s.lesson) p) x
 where x.id = b.id and (b.catalog_id, b.lesson_no) is distinct from (x.catalog_id, x.lesson_no) and b.catalog_id is null;

-- 內容改了就加一版（App 用來判斷有沒有修正、AI 用來判斷看的是不是舊的），字數跟著算
create or replace function 管理.book_changed() returns trigger
language plpgsql set search_path = public as $$
begin
  new.word_count := jsonb_array_length(new.words);
  -- 只改了名稱（後台直接改資料）：重新對課本列表和第幾課
  if (new.publisher, new.book) is distinct from (old.publisher, old.book) and new.catalog_id is not distinct from old.catalog_id
     and not exists (select 1 from juango_book_catalog c where c.id = new.catalog_id and (c.publisher, c.book) = (new.publisher, new.book)) then
    new.catalog_id := (管理.book_place(null, new.publisher, new.book, new.lesson)).catalog_id;
  end if;
  if new.lesson is distinct from old.lesson then new.lesson_no := 管理.lesson_no(new.lesson); end if;
  if (new.words, new.publisher, new.book, new.lesson) is distinct from (old.words, old.publisher, old.book, old.lesson) then new.rev := old.rev + 1; end if;
  return new;
end $$;
-- 修訂通過：蓋回原本那一課。放在觸發器，AI、後台審核、直接改資料都算
create or replace function 管理.book_merge() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update juango_book_submissions set publisher = new.publisher, book = new.book, lesson = new.lesson, catalog_id = new.catalog_id,
    lesson_no = new.lesson_no, words = new.words, status = 'approved', note = '', reviewed_at = now() where id = new.replaces;
  return null;
end $$;
-- 課本列表改了名稱：用到的投稿一起改；新增課本：之前打字、對得上的投稿歸進來
create or replace function 管理.catalog_changed() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_when = 'BEFORE' then new.updated_at := now(); return new; end if;
  if tg_op = 'INSERT' then
    update juango_book_submissions b set catalog_id = new.id, publisher = new.publisher, book = new.book
     where b.catalog_id is null and (管理.book_place(null, b.publisher, b.book, b.lesson)).catalog_id = new.id;
  else
    update juango_book_submissions set publisher = new.publisher, book = new.book where catalog_id = new.id;
  end if;
  return null;
end $$;
drop trigger if exists catalog_time on public.juango_book_catalog;
create trigger catalog_time before update on public.juango_book_catalog for each row execute function 管理.catalog_changed();
drop trigger if exists catalog_names on public.juango_book_catalog;
create trigger catalog_names after update on public.juango_book_catalog for each row
  when ((new.publisher, new.book) is distinct from (old.publisher, old.book)) execute function 管理.catalog_changed();
drop trigger if exists catalog_added on public.juango_book_catalog;
create trigger catalog_added after insert on public.juango_book_catalog for each row execute function 管理.catalog_changed();
revoke all on function 管理.catalog_changed(), 管理.digits(text), 管理.book_key(text, text), 管理.lesson_no(text), 管理.book_place(bigint, text, text, text),
  管理.book_changed(), 管理.book_merge() from public, anon, authenticated;
drop trigger if exists book_changed on public.juango_book_submissions;
create trigger book_changed before update on public.juango_book_submissions for each row execute function 管理.book_changed();
drop trigger if exists book_merge on public.juango_book_submissions;
create trigger book_merge after update of status on public.juango_book_submissions for each row
  when (new.status = 'approved' and old.status <> 'approved' and new.replaces is not null) execute function 管理.book_merge();

-- 投稿時選課本用
create or replace function public.book_catalog() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'publisher', publisher, 'book', book, 'lessons', lessons) order by sort, id), '[]'::jsonb)
  from juango_book_catalog where active
$$;

-- ------------------------------------------------------------------ 投稿

-- 投稿或改了再送。單字：[{"w":"harbor","pos":"n.","zh":["港口"]}]，5～300 個，每個都要有中文。
--   p_id 空白是新的；p_catalog 是列表裡的課本，空白就用後面打的書名（一定由人審，見 56 的 book_review_save）
create or replace function public.book_save(p_id bigint, p_catalog bigint, p_publisher text, p_book text, p_lesson text, p_words jsonb) returns bigint
language plpgsql security definer set search_path = public as $$
declare w jsonb; n int; r bigint := p_id; s juango_book_submissions; x record; v_replaces bigint;
begin
  if auth.uid() is null then raise exception '請先登入'; end if;
  select * into x from 管理.book_place(p_catalog, p_publisher, p_book, p_lesson);
  if x.book = '' or x.lesson = '' then raise exception '請填寫書名和課次'; end if;
  if char_length(x.book) > 40 or char_length(x.lesson) > 40 or char_length(x.publisher) > 20 then raise exception '名稱太長'; end if;
  if jsonb_typeof(p_words) is distinct from 'array' or jsonb_array_length(p_words) > 300 then raise exception '一次最多投稿 300 個字'; end if;
  perform pg_advisory_xact_lock(hashtext('juango_book_submissions:' || auth.uid()::text));
  if p_id is not null then
    select * into s from juango_book_submissions where id = p_id and user_id = auth.uid() and (replaces is null or status <> 'approved') for update;
    if not found then raise exception '找不到這份投稿，請重新整理'; end if;
    if s.status = 'approved' then   -- 已公開的：改在修訂那一份，大家看到的先不變
      v_replaces := s.id; r := null;
      select id into r from juango_book_submissions where replaces = s.id and status <> 'approved' for update;
    end if;
  end if;
  if (select count(*) from juango_book_submissions where user_id = auth.uid() and status = 'pending' and id is distinct from r) >= 20 then
    raise exception '還有 20 份投稿在審核中，請等審核完再投稿';
  end if;
  select jsonb_agg(jsonb_build_object('w', term, 'pos', left(coalesce(y->>'pos', ''), 20), 'zh', zh) order by i), count(*) into w, n
  from (
    select distinct on (term) i, y, term, zh from (
      select i, y, lower(trim(y->>'w')) term,
             (select jsonb_agg(left(trim(z), 60)) from (select z from jsonb_array_elements_text(
                case when jsonb_typeof(y->'zh') = 'array' then y->'zh' else '[]'::jsonb end) z where trim(z) <> '' limit 8) s) zh
      from jsonb_array_elements(p_words) with ordinality e(y, i)) q
    where term ~ '^[a-z][a-z .''/()-]*$' and char_length(term) <= 60 and zh is not null
    order by term, i) d;
  if coalesce(n, 0) < 5 then raise exception '至少要有 5 個附中文意思的單字'; end if;
  if p_id is not null and (s.publisher, s.book, s.lesson, s.words) is not distinct from (x.publisher, x.book, x.lesson, w) then
    if s.status = 'pending' then return s.id; end if;
    raise exception '內容沒有變更';
  end if;
  if r is null then
    insert into juango_book_submissions (user_id, catalog_id, publisher, book, lesson, lesson_no, words, word_count, replaces, base_rev)
    values (auth.uid(), x.catalog_id, x.publisher, x.book, x.lesson, x.lesson_no, w, n, v_replaces, case when v_replaces is not null then s.rev end) returning id into r;
    return r;
  end if;
  update juango_book_submissions set catalog_id = x.catalog_id, publisher = x.publisher, book = x.book, lesson = x.lesson, lesson_no = x.lesson_no,
    words = w, status = 'pending', note = '', reviewed_at = null, sent_at = clock_timestamp() where id = r;
  -- 重新送審：AI 再看一次、再通知開發者一次，之前的通知紀錄不算（欄位和表在 56、67、72）
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'juango_book_submissions' and column_name = 'ai_verdict') then
    execute 'update public.juango_book_submissions set ai_verdict = null, ai_reason = '''', ai_try_at = null, ai_tries = 0, notified_at = null where id = $1' using r;
  end if;
  if to_regclass('管理.notices') is not null then execute 'delete from 管理.notices where key = ''book'' and id = $1' using r::text; end if;
  if to_regclass('管理.report_replies') is not null then
    execute 'delete from 管理.report_replies where report_table = ''juango_book_submissions'' and report_id = $1' using r::text;
  end if;
  return r;
end $$;
-- 1.1.0 以前的 App 用這個，書名是打字的
create or replace function public.book_submit(p_publisher text, p_book text, p_lesson text, p_words jsonb) returns bigint
language sql security definer set search_path = public as $$ select book_save(null, null, p_publisher, p_book, p_lesson, p_words) $$;

-- 我投稿過的（不含單字），最新的在前面。通過的修訂已經併回原本那一課，不列
create or replace function public.book_submissions_mine() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'publisher', publisher, 'book', book, 'lesson', lesson,
    'word_count', word_count, 'status', status, 'note', note, 'catalog_id', catalog_id, 'lesson_no', lesson_no, 'rev', rev, 'replaces', replaces) order by id desc), '[]'::jsonb)
  from (select * from juango_book_submissions where user_id = auth.uid() and (replaces is null or status <> 'approved') order by id desc limit 100) s
$$;

-- 收回自己還沒核准的投稿。收回修訂時，已公開的那一課不變
create or replace function public.book_submission_remove(p_id bigint) returns void
language sql security definer set search_path = public as $$
  delete from juango_book_submissions where id = p_id and user_id = auth.uid() and status <> 'approved'
$$;

-- 找已公開的：書名、出版社、課次任一個含關鍵字（不管空格）；空白就列出全部。課次照數字排，L10 在 L9 後面
create or replace function public.book_search(p_query text default '') returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'publisher', publisher, 'book', book, 'lesson', lesson,
    'word_count', word_count, 'catalog_id', catalog_id, 'lesson_no', lesson_no, 'rev', rev) order by o), '[]'::jsonb)
  from (select b.*, row_number() over (order by c.sort nulls last, b.publisher, b.book, b.lesson_no nulls last, b.lesson, b.id) o
        from juango_book_submissions b left join juango_book_catalog c on c.id = b.catalog_id
        where b.status = 'approved' and b.replaces is null
          and strpos(regexp_replace(lower(b.publisher || b.book || b.lesson), '\s', '', 'g'), regexp_replace(lower(coalesce(p_query, '')), '\s', '', 'g')) > 0
        order by o limit 500) s
$$;

create or replace function public.book_words(p_id bigint) returns jsonb
language sql stable security definer set search_path = public as $$
  select words from juango_book_submissions where id = p_id and ((status = 'approved' and replaces is null) or user_id = auth.uid())
$$;

-- 回報已公開的一課：放進單字回報（01 的 report_word），exam_ref 記是哪一課，後台、通知和次數上限都共用。
-- 單字：spelling 拼字、pos 詞性、meaning 中文、other；整課（p_word 空白）：book 書名或課次、missing 缺字、other
-- 正式環境的限制沿用舊表名（word_reports_kind_check），所以照欄位找
do $$ declare c text; begin
  for c in select conname from pg_constraint where conrelid = to_regclass('public.juango_word_reports') and contype = 'c' and conkey = array[(select attnum from pg_attribute where attrelid = conrelid and attname = 'kind')] loop
    execute format('alter table public.juango_word_reports drop constraint %I', c);
  end loop;
end $$;
alter table if exists public.juango_word_reports add constraint juango_word_reports_kind_check
  check (kind in ('meaning','ipa','pos','example','example_zh','audio','similar','level','exam','other','spelling','book','missing'));
create or replace function public.book_report(p_client_id uuid, p_id bigint, p_word text, p_kind text, p_note text,
  p_app_version text, p_platform text, p_device text) returns text
language plpgsql security definer set search_path = public as $$
declare s juango_book_submissions; w jsonb;
begin
  select * into s from juango_book_submissions where id = p_id and status = 'approved' and replaces is null;
  if not found then raise exception '這一課已經下架'; end if;
  if p_word is not null then
    select x into w from jsonb_array_elements(s.words) x where x->>'w' = lower(p_word);
    if w is null then raise exception '這個單字已經更新，請重新整理'; end if;
  end if;
  if not (p_kind = any(case when p_word is null then array['book', 'missing', 'other'] else array['spelling', 'pos', 'meaning', 'other'] end)) then raise exception 'bad kind'; end if;
  if p_kind in ('missing', 'other') and coalesce(trim(p_note), '') = '' then raise exception '請填寫說明'; end if;
  return report_word(p_client_id, p_word, 'book:' || s.id, p_kind, p_note,
    jsonb_strip_nulls(jsonb_build_object('publisher', s.publisher, 'book', s.book, 'lesson', s.lesson, 'word', w)), p_app_version, p_platform, p_device);
end $$;

create or replace view 管理.課本投稿 as
select id as "編號", case status when 'pending' then '待審' when 'approved' then '已公開' else '已退回' end as "狀態",
       publisher as "出版社", book as "書名", lesson as "課次", word_count as "字數",
       (select string_agg((x->>'w') || ' ' || (x->>'pos') || ' ' || (select string_agg(z, '；') from jsonb_array_elements_text(x->'zh') z), E'\n')
          from jsonb_array_elements(words) x) as "單字",
       note as "退回原因", created_at at time zone 'Asia/Taipei' as "投稿時間", reviewed_at at time zone 'Asia/Taipei' as "審核時間", replaces as "修訂的編號"
from public.juango_book_submissions order by status = 'pending' desc, id desc;
revoke all on 管理.課本投稿 from public, anon, authenticated;

create or replace function 管理.核准投稿(p_id bigint) returns text
language plpgsql set search_path = public as $$
begin
  update juango_book_submissions set status = 'approved', note = '', reviewed_at = now() where id = p_id;
  return case when found then '已公開' else '找不到這份投稿' end;
end $$;
create or replace function 管理.退回投稿(p_id bigint, p_note text default '') returns text
language plpgsql set search_path = public as $$
begin
  if exists (select 1 from juango_book_submissions where id = p_id and status = 'approved' and replaces is not null) then return '此修訂已套用，無法退回'; end if;
  update juango_book_submissions set status = 'rejected', note = left(coalesce(p_note, ''), 200), reviewed_at = now() where id = p_id;
  return case when found then '已退回' else '找不到這份投稿' end;
end $$;
revoke all on function 管理.核准投稿(bigint), 管理.退回投稿(bigint, text) from public, anon, authenticated;

do $$ declare f text; begin
  foreach f in array array['book_submit(text, text, text, jsonb)', 'book_save(bigint, bigint, text, text, text, jsonb)', 'book_submissions_mine()', 'book_submission_remove(bigint)',
    'book_search(text)', 'book_words(bigint)', 'book_catalog()', 'book_report(uuid, bigint, text, text, text, text, text, text)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
    -- 沒登入也能看和回報
    if f ~ '^book_(search|words|catalog|report)' then execute format('grant execute on function public.%s to anon', f); end if;
  end loop;
end $$;
