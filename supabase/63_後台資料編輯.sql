-- 後台（捲字 Adm）讀、改、刪資料。只有 service_role 能叫（functions/admin-data，要後台密碼）。可以重跑。
--
-- 開放 public 的每一張表，加上 auth.users（帳號）和 storage.objects（檔案）。
-- 例外：沒有主鍵的表和下面的舊資料表只能看；公告只能刪（改狀態或對象會把推播發出去）。
-- 權杖、雜湊欄位不送出。改或刪之前的舊資料存在 juango_admin_undo，超過 30 天的在下一次改刪時清掉。

create table if not exists public.juango_admin_undo (
  id bigserial primary key,
  at timestamptz not null default now(),
  tbl text not null,
  op text not null,        -- UPDATE / DELETE
  old jsonb,               -- 刪帳號只留 id：帳號的資料要真的刪掉
  old_token jsonb          -- 權杖、雜湊另外放：欄位名結尾是 _token，後台看不到，要還原時還在
);
alter table public.juango_admin_undo enable row level security;
revoke all on public.juango_admin_undo from anon, authenticated;
revoke all on sequence public.juango_admin_undo_id_seq from anon, authenticated;

-- 寫進 SQL 用的表名；不開放的回 null
create or replace function public.admin_data_rel(p_table text) returns text
language sql stable set search_path = public as $$
  select case
    when p_table = 'auth.users' then 'auth.users'
    when p_table = 'storage.objects' then case when to_regclass('storage.objects') is not null then 'storage.objects' end
    else (select format('public.%I', c.relname) from pg_class c
          where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') and c.relname = p_table)
  end
$$;

create or replace function public.admin_data_pk(p_table text) returns text[]
language sql stable set search_path = public as $$
  select case p_table
    when 'auth.users' then array['id']
    when 'storage.objects' then array['bucket_id', 'name']
    else (select array_agg(a.attname::text order by array_position(i.indkey::int2[], a.attnum))
          from pg_index i join pg_attribute a on a.attrelid = i.indrelid and a.attnum = any (i.indkey)
          where i.indrelid = to_regclass(public.admin_data_rel(p_table)) and i.indisprimary)
  end
$$;

-- full 可改可刪、delete 只能刪、read 只能看
create or replace function public.admin_data_mode(p_table text) returns text
language sql stable set search_path = public as $$
  select case
    when public.admin_data_rel(p_table) is null then null
    when p_table = 'juango_admin_undo' or public.admin_data_pk(p_table) is null then 'read'
    when p_table in ('juango_announcements', 'storage.objects') then 'delete'
    else 'full'
  end
$$;

create or replace function public.admin_data_cols(p_table text) returns jsonb
language sql stable set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
      'name', a.attname, 'type', format_type(a.atttypid, a.atttypmod),
      'pk', a.attname = any (coalesce(public.admin_data_pk(p_table), '{}')),
      'editable', public.admin_data_mode(p_table) = 'full'
        and not a.attname = any (public.admin_data_pk(p_table))
        and a.attgenerated = '' and a.attidentity <> 'a'
        and (p_table <> 'auth.users' or a.attname in ('email_confirmed_at', 'banned_until'))
    ) order by a.attnum), '[]')
  from pg_attribute a
  where a.attrelid = to_regclass(public.admin_data_rel(p_table)) and a.attnum > 0 and not a.attisdropped
    and a.attname !~ '(^|_)(token|token_hash|ip_hash|email_hash|password)$'
    and (p_table <> 'auth.users' or a.attname in ('id', 'email', 'phone', 'email_confirmed_at', 'last_sign_in_at', 'banned_until', 'created_at'))
    and (p_table <> 'storage.objects' or a.attname in ('bucket_id', 'name', 'metadata', 'created_at'))
$$;

-- 一列給後台看的樣子：key 是主鍵的雜湊（主鍵本身可能是權杖），rev 是整列的雜湊（改刪時比對有沒有被動過）。
-- 超過 p_max 字的值截斷並列在 cut，這種欄位後台不給改
create or replace function public.admin_data_show(p_row jsonb, p_cols jsonb, p_pk text[], p_max int) returns jsonb
language sql stable set search_path = public as $$
  with f as (
    select c->>'name' as k, p_row->(c->>'name') as val,
           coalesce(p_row->>(c->>'name'), '') as txt
    from jsonb_array_elements(p_cols) c
  )
  select jsonb_build_object(
    'key', case when p_pk is not null then md5((select jsonb_object_agg(k, p_row->k) from unnest(p_pk) k)::text) end,
    'rev', md5(p_row::text),
    'v', coalesce((select jsonb_object_agg(k, case when length(txt) > p_max then to_jsonb(left(txt, p_max) || '…') else val end) from f), '{}'),
    'cut', coalesce((select jsonb_agg(k) from f where length(txt) > p_max), '[]'))
$$;

create or replace function public.admin_data_tables() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare k text; n bigint; out jsonb := '[]';
begin
  for k in
    select 'auth.users'
    union all select 'storage.objects' where to_regclass('storage.objects') is not null
    union all (select c.relname::text from pg_class c
               where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') order by 1)
  loop
    execute 'select count(*) from ' || public.admin_data_rel(k) into n;
    out := out || jsonb_build_object('table', k, 'count', n, 'mode', public.admin_data_mode(k));
  end loop;
  return out;
end $$;

create or replace function public.admin_data_rows(p_table text, p_limit int default 25, p_offset int default 0, p_search text default '') returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_rel text := public.admin_data_rel(p_table);
  v_cols jsonb; v_pk text[]; v_names text[]; v_order text; n bigint; v_rows jsonb; v_from text;
  v_like text := '%' || replace(replace(replace(trim(coalesce(p_search, '')), '\', '\\'), '%', '\%'), '_', '\_') || '%';
begin
  if v_rel is null then raise exception 'unknown table'; end if;
  v_cols := public.admin_data_cols(p_table);
  v_pk := public.admin_data_pk(p_table);
  v_names := array(select c->>'name' from jsonb_array_elements(v_cols) c);
  -- 新的在前；沒有時間欄位就照實際存放順序倒過來
  select quote_ident(x) || ' desc nulls last' into v_order
    from unnest(array['created_at', 'updated_at', 'at', 'added_at', 'received_at', 'checked_at', 'day']) x
    where x = any (v_names) limit 1;
  v_order := coalesce(v_order, 'ctid desc');
  -- 搜尋只看送得出去的欄位
  v_from := 'from ' || v_rel || ' t where $1 = ''%%'' or (select string_agg(coalesce(to_jsonb(t)->>k, ''''), '' '') from unnest($2) k) ilike $1';
  execute 'select count(*) ' || v_from into n using v_like, v_names;
  execute 'select coalesce(jsonb_agg(public.admin_data_show(to_jsonb(s) - ''_ord'', $3, $4, 200) order by s._ord), ''[]'') from ('
       || 'select t.*, row_number() over (order by ' || v_order || ') as _ord ' || v_from
       || ' order by _ord limit $5 offset $6) s'
    into v_rows using v_like, v_names, v_cols, v_pk,
      least(greatest(coalesce(p_limit, 25), 1), 100), greatest(coalesce(p_offset, 0), 0);
  -- 排序用的 _ord 不算進 rev，改刪時比對的是原本那一列
  return jsonb_build_object('total', n, 'mode', public.admin_data_mode(p_table), 'cols', v_cols, 'rows', v_rows);
end $$;

-- 找到那一列的 ctid（key 是主鍵雜湊）
create or replace function public.admin_data_find(p_table text, p_key text) returns tid
language plpgsql security definer set search_path = public as $$
declare v_pk text[] := public.admin_data_pk(p_table); v tid;
begin
  if public.admin_data_rel(p_table) is null or v_pk is null then return null; end if;
  execute 'select t.ctid from ' || public.admin_data_rel(p_table) || ' t where md5((select jsonb_object_agg(k, to_jsonb(t)->k) from unnest($1) k)::text) = $2'
    into v using v_pk, p_key;
  return v;
end $$;

-- 一列的完整內容，加上刪掉它會連帶動到什麼
create or replace function public.admin_data_row(p_table text, p_key text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_rel text := public.admin_data_rel(p_table);
  v_ctid tid := public.admin_data_find(p_table, p_key);
  v_row jsonb; r record; n bigint; v_cascade jsonb := '[]';
begin
  if v_ctid is null then return null; end if;
  execute 'select to_jsonb(t) from ' || v_rel || ' t where ctid = $1' into v_row using v_ctid;
  for r in
    select c.conrelid::regclass::text as child, a.attname as col, f.attname as ref, c.confdeltype as del
    from pg_constraint c
    join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
    join pg_attribute f on f.attrelid = c.confrelid and f.attnum = c.confkey[1]
    where c.contype = 'f' and c.confrelid = to_regclass(v_rel) and c.connamespace = 'public'::regnamespace
  loop
    execute format('select count(*) from %s t where to_jsonb(t)->>%L = $1', r.child, r.col) into n using v_row->>r.ref;
    if n > 0 then
      v_cascade := v_cascade || jsonb_build_object('table', replace(r.child, 'public.', ''), 'rows', n,
        'effect', case r.del when 'c' then '一起刪掉' when 'n' then '欄位清空' else '會擋住刪除' end);
    end if;
  end loop;
  return public.admin_data_show(v_row, public.admin_data_cols(p_table), public.admin_data_pk(p_table), 20000)
    || jsonb_build_object('cols', public.admin_data_cols(p_table), 'mode', public.admin_data_mode(p_table), 'cascade', v_cascade);
end $$;

-- 改或刪一列。回 ok／gone（找不到）／changed（看過之後被動過）／readonly／column（有不能改的欄位）
create or replace function public.admin_data_apply(p_table text, p_key text, p_rev text, p_patch jsonb default null, p_delete boolean default false) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_rel text := public.admin_data_rel(p_table);
  v_mode text := public.admin_data_mode(p_table);
  v_ctid tid; v_row jsonb; v_set text;
begin
  -- 檔案要走 Storage API 刪（admin-data 函式處理），直接刪這張表會留下檔案
  if v_mode is null or v_mode = 'read' or p_table = 'storage.objects' or (not p_delete and v_mode <> 'full') then return 'readonly'; end if;
  v_ctid := public.admin_data_find(p_table, p_key);
  if v_ctid is null then return 'gone'; end if;
  execute 'select to_jsonb(t) from ' || v_rel || ' t where ctid = $1 for update' into v_row using v_ctid;
  if v_row is null or md5(v_row::text) is distinct from p_rev then return 'changed'; end if;

  if not p_delete then
    if coalesce(p_patch, '{}') = '{}' or exists (
      select 1 from jsonb_object_keys(p_patch) k
      where not exists (select 1 from jsonb_array_elements(public.admin_data_cols(p_table)) c
                        where c->>'name' = k and (c->>'editable')::boolean)) then
      return 'column';
    end if;
  end if;

  delete from juango_admin_undo where at < now() - interval '30 days';
  if p_table = 'auth.users' then v_row := jsonb_build_object('id', v_row->'id'); end if;
  insert into juango_admin_undo (tbl, op, old, old_token)
  select p_table, case when p_delete then 'DELETE' else 'UPDATE' end,
    coalesce(jsonb_object_agg(key, value) filter (where key !~ '(^|_)(token|token_hash|ip_hash|email_hash|password)$'), '{}'),
    jsonb_object_agg(key, value) filter (where key ~ '(^|_)(token|token_hash|ip_hash|email_hash|password)$')
  from jsonb_each(v_row);

  if p_delete then
    execute 'delete from ' || v_rel || ' where ctid = $1' using v_ctid;
  else
    select string_agg(format('%1$I = r.%1$I', k), ', ') into v_set from jsonb_object_keys(p_patch) k;
    execute 'update ' || v_rel || ' t set ' || v_set || ' from jsonb_populate_record(null::' || v_rel || ', $1) r where t.ctid = $2'
      using p_patch, v_ctid;
  end if;
  return 'ok';
end $$;

revoke all on function public.admin_data_rel(text), public.admin_data_pk(text), public.admin_data_mode(text),
  public.admin_data_cols(text), public.admin_data_show(jsonb, jsonb, text[], int), public.admin_data_tables(),
  public.admin_data_rows(text, int, int, text), public.admin_data_find(text, text), public.admin_data_row(text, text),
  public.admin_data_apply(text, text, text, jsonb, boolean) from public, anon, authenticated;
grant execute on function public.admin_data_tables(), public.admin_data_rows(text, int, int, text),
  public.admin_data_row(text, text), public.admin_data_apply(text, text, text, jsonb, boolean) to service_role;
