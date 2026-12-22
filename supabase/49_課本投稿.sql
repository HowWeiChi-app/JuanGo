-- 課本單字投稿：學生把自己整理的課本單字（英文、詞性、中文）送出，審核通過後大家都能加入。
-- 只收單字本身和書名、課次，不收照片、課文和例句。要在 20_資料庫整理.sql（建立「管理」）之後，可以重跑。
--
-- 怎麼審核（SQL Editor）：
--   待審的在 管理.課本投稿，單字在 "單字" 那一欄。
--   select 管理.核准投稿(12);
--   select 管理.退回投稿(12, '第 3 課的單字不完整');   -- 原因會顯示給投稿的人
-- 已經公開的也可以用 退回投稿 下架。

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

-- 投稿。單字：[{"w":"harbor","pos":"n.","zh":["港口"]}]，5～300 個，每個都要有中文
create or replace function public.book_submit(p_publisher text, p_book text, p_lesson text, p_words jsonb) returns bigint
language plpgsql security definer set search_path = public as $$
declare w jsonb; n int; r bigint;
  b text := trim(regexp_replace(coalesce(p_book, ''), '\s+', ' ', 'g'));
  l text := trim(regexp_replace(coalesce(p_lesson, ''), '\s+', ' ', 'g'));
begin
  if auth.uid() is null then raise exception '請先登入'; end if;
  if b = '' or l = '' then raise exception '請填寫書名和課次'; end if;
  if char_length(b) > 40 or char_length(l) > 40 or char_length(trim(coalesce(p_publisher, ''))) > 20 then raise exception '名稱太長'; end if;
  if jsonb_typeof(p_words) is distinct from 'array' or jsonb_array_length(p_words) > 300 then raise exception '一次最多投稿 300 個字'; end if;
  perform pg_advisory_xact_lock(hashtext('juango_book_submissions:' || auth.uid()::text));
  if (select count(*) from juango_book_submissions where user_id = auth.uid() and status = 'pending') >= 20 then
    raise exception '還有 20 份投稿在審核中，請等審核完再投稿';
  end if;
  select jsonb_agg(jsonb_build_object('w', term, 'pos', left(coalesce(x->>'pos', ''), 20), 'zh', zh) order by i), count(*) into w, n
  from (
    select distinct on (term) i, x, term, zh from (
      select i, x, lower(trim(x->>'w')) term,
             (select jsonb_agg(left(trim(z), 60)) from (select z from jsonb_array_elements_text(
                case when jsonb_typeof(x->'zh') = 'array' then x->'zh' else '[]'::jsonb end) z where trim(z) <> '' limit 8) s) zh
      from jsonb_array_elements(p_words) with ordinality e(x, i)) q
    where term ~ '^[a-z][a-z .''/()-]*$' and char_length(term) <= 60 and zh is not null
    order by term, i) d;
  if coalesce(n, 0) < 5 then raise exception '至少要有 5 個附中文意思的單字'; end if;
  insert into juango_book_submissions (user_id, publisher, book, lesson, words, word_count)
  values (auth.uid(), trim(coalesce(p_publisher, '')), b, l, w, n) returning id into r;
  return r;
end $$;

-- 我投稿過的（不含單字），最新的在前面
create or replace function public.book_submissions_mine() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'publisher', publisher, 'book', book, 'lesson', lesson,
    'word_count', word_count, 'status', status, 'note', note) order by id desc), '[]'::jsonb)
  from (select * from juango_book_submissions where user_id = auth.uid() order by id desc limit 100) s
$$;

-- 收回自己還沒核准的投稿
create or replace function public.book_submission_remove(p_id bigint) returns void
language sql security definer set search_path = public as $$
  delete from juango_book_submissions where id = p_id and user_id = auth.uid() and status <> 'approved'
$$;

-- 找已公開的：書名、出版社、課次任一個含關鍵字；空白就列出全部
create or replace function public.book_search(p_query text default '') returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'publisher', publisher, 'book', book, 'lesson', lesson,
    'word_count', word_count) order by publisher, book, lesson, id), '[]'::jsonb)
  from (select * from juango_book_submissions
        where status = 'approved' and strpos(lower(publisher || ' ' || book || ' ' || lesson), lower(trim(coalesce(p_query, '')))) > 0
        order by publisher, book, lesson, id limit 200) s
$$;

create or replace function public.book_words(p_id bigint) returns jsonb
language sql stable security definer set search_path = public as $$
  select words from juango_book_submissions where id = p_id and (status = 'approved' or user_id = auth.uid())
$$;

create schema if not exists 管理;
create or replace view 管理.課本投稿 as
select id as "編號", case status when 'pending' then '待審' when 'approved' then '已公開' else '已退回' end as "狀態",
       publisher as "出版社", book as "書名", lesson as "課次", word_count as "字數",
       (select string_agg((x->>'w') || ' ' || (x->>'pos') || ' ' || (select string_agg(z, '；') from jsonb_array_elements_text(x->'zh') z), E'\n')
          from jsonb_array_elements(words) x) as "單字",
       note as "退回原因", created_at at time zone 'Asia/Taipei' as "投稿時間", reviewed_at at time zone 'Asia/Taipei' as "審核時間"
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
  update juango_book_submissions set status = 'rejected', note = left(coalesce(p_note, ''), 200), reviewed_at = now() where id = p_id;
  return case when found then '已退回' else '找不到這份投稿' end;
end $$;
revoke all on function 管理.核准投稿(bigint), 管理.退回投稿(bigint, text) from public, anon, authenticated;

revoke all on function public.book_submit(text, text, text, jsonb), public.book_submissions_mine(),
  public.book_submission_remove(bigint), public.book_search(text), public.book_words(bigint) from public, anon;
grant execute on function public.book_submit(text, text, text, jsonb), public.book_submissions_mine(),
  public.book_submission_remove(bigint) to authenticated;
grant execute on function public.book_search(text), public.book_words(bigint) to anon, authenticated;
