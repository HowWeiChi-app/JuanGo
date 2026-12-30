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
alter table public.juango_admin_undo add column if not exists cols text[];             -- 改了哪些欄位；還原時只動這些
alter table public.juango_admin_undo add column if not exists children_token jsonb;     -- 刪除時連帶刪掉的列（可能有權杖，欄位名這樣取才不會送到後台）
alter table public.juango_admin_undo add column if not exists restored_at timestamptz;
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
        and (p_table <> 'auth.users' or a.attname in ('email_confirmed_at', 'banned_until')),
      -- 新增一筆時能填的、一定要填的
      'insert', public.admin_data_mode(p_table) = 'full' and p_table <> 'auth.users' and a.attgenerated = '' and a.attidentity <> 'a',
      'required', a.attnotnull and not a.atthasdef and a.attidentity = ''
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

-- 刪掉這一列會連帶刪掉的列（一層一層往下，上層在前，還原時照順序放回去）。內部用
create or replace function public.admin_data_children(p_rel regclass, p_row jsonb, p_depth int default 0) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c record; v_on text; v_rows jsonb; v_out jsonb := '[]'; x jsonb;
begin
  if p_depth > 5 then return v_out; end if;
  for c in select conrelid::regclass as child, conkey, confkey from pg_constraint
            where contype = 'f' and confdeltype = 'c' and confrelid = p_rel and connamespace = 'public'::regnamespace loop
    select string_agg(format('t.%I = r.%I', a.attname, f.attname), ' and ') into v_on
      from unnest(c.conkey, c.confkey) k(a, f)
      join pg_attribute a on a.attrelid = c.child and a.attnum = k.a
      join pg_attribute f on f.attrelid = p_rel and f.attnum = k.f;
    execute format('select coalesce(jsonb_agg(to_jsonb(t)), ''[]'') from %s t, jsonb_populate_record(null::%s, $1) r where %s', c.child, p_rel, v_on)
      into v_rows using p_row;
    v_out := v_out || coalesce((select jsonb_agg(jsonb_build_object('t', c.child::text, 'r', e)) from jsonb_array_elements(v_rows) e), '[]');
    if exists (select 1 from pg_constraint where contype = 'f' and confdeltype = 'c' and confrelid = c.child) then
      for x in select * from jsonb_array_elements(v_rows) loop
        v_out := v_out || public.admin_data_children(c.child, x, p_depth + 1);
      end loop;
    end if;
  end loop;
  return v_out;
end $$;

-- 改刪之前存一份。帳號只留 id 和要改的欄位：刪帳號就是資料要真的刪掉。內部用
create or replace function public.admin_data_save(p_table text, p_op text, p_row jsonb, p_cols text[] default null, p_children jsonb default null) returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from juango_admin_undo where at < now() - interval '30 days';
  if p_table = 'auth.users' then
    p_row := (select jsonb_object_agg(key, value) from jsonb_each(p_row) where key = 'id' or key = any (coalesce(p_cols, '{}')));
    p_children := null;
  end if;
  insert into juango_admin_undo (tbl, op, cols, children_token, old, old_token)
  select p_table, p_op, p_cols, p_children,
    coalesce(jsonb_object_agg(key, value) filter (where key !~ '(^|_)(token|token_hash|ip_hash|email_hash|password)$'), '{}'),
    jsonb_object_agg(key, value) filter (where key ~ '(^|_)(token|token_hash|ip_hash|email_hash|password)$')
  from jsonb_each(p_row);
end $$;

-- 照內容放進一列（只填有給的欄位）。已經有同樣主鍵的就不動，回 false。內部用
create or replace function public.admin_data_put(p_rel regclass, p_row jsonb, p_skip boolean) returns boolean
language plpgsql security definer set search_path = public as $$
declare v_cols text; n bigint;
begin
  select string_agg(quote_ident(attname), ', ' order by attnum) into v_cols from pg_attribute
   where attrelid = p_rel and attnum > 0 and not attisdropped and attgenerated = '' and p_row ? attname;
  execute format('insert into %1$s (%2$s) overriding system value select %2$s from jsonb_populate_record(null::%1$s, $1)%3$s',
    p_rel, v_cols, case when p_skip then ' on conflict do nothing' else '' end) using p_row;
  get diagnostics n = row_count;
  return n > 0;
end $$;

-- 新增一筆：沒填的用資料表的預設值。回 ok／readonly／column
create or replace function public.admin_data_insert(p_table text, p_values jsonb) returns text
language plpgsql security definer set search_path = public as $$
begin
  if public.admin_data_mode(p_table) is distinct from 'full' or p_table = 'auth.users' then return 'readonly'; end if;
  if coalesce(p_values, '{}') = '{}' or exists (
    select 1 from jsonb_object_keys(p_values) k
    where not exists (select 1 from jsonb_array_elements(public.admin_data_cols(p_table)) c where c->>'name' = k and (c->>'insert')::boolean)) then
    return 'column';
  end if;
  perform public.admin_data_put(to_regclass(public.admin_data_rel(p_table)), p_values, false);
  return 'ok';
end $$;

-- 還原一次改刪。改的只放回當時改的欄位；刪的連帶一起放回去。
-- 回 ok／gone（那一筆現在不在了）／exists（已經有同一筆）／restored（還原過了）／norestore（刪帳號、檔案、公告救不回來）
create or replace function public.admin_data_restore(p_id bigint) returns text
language plpgsql security definer set search_path = public as $$
declare
  u juango_admin_undo; v_rel text; v_row jsonb; v_now jsonb; v_pk text[]; v_ctid tid; v_cols text[]; x jsonb;
begin
  select * into u from juango_admin_undo where id = p_id for update;
  if u.id is null then return 'gone'; end if;
  if u.restored_at is not null then return 'restored'; end if;
  if u.tbl in ('storage.objects', 'juango_announcements') or (u.tbl = 'auth.users' and u.op = 'DELETE') then return 'norestore'; end if;
  v_rel := public.admin_data_rel(u.tbl);
  if v_rel is null then return 'norestore'; end if;
  v_row := u.old || coalesce(u.old_token, '{}');

  if u.op = 'DELETE' then
    if not public.admin_data_put(to_regclass(v_rel), v_row, true) then return 'exists'; end if;
    for x in select * from jsonb_array_elements(coalesce(u.children_token, '[]')) loop
      perform public.admin_data_put(to_regclass(x->>'t'), x->'r', true);
    end loop;
  else
    v_pk := public.admin_data_pk(u.tbl);
    v_ctid := public.admin_data_find(u.tbl, md5((select jsonb_object_agg(k, v_row->k) from unnest(v_pk) k)::text));
    if v_ctid is null then return 'gone'; end if;
    execute 'select to_jsonb(t) from ' || v_rel || ' t where ctid = $1 for update' into v_now using v_ctid;
    select array_agg(a.attname::text) into v_cols from pg_attribute a
     where a.attrelid = to_regclass(v_rel) and a.attnum > 0 and not a.attisdropped and a.attgenerated = ''
       and v_row ? a.attname and not a.attname = any (v_pk) and (u.cols is null or a.attname = any (u.cols));
    perform public.admin_data_save(u.tbl, 'UPDATE', v_now, v_cols);   -- 還原也能再還原
    execute 'update ' || v_rel || ' t set ' || (select string_agg(format('%1$I = r.%1$I', k), ', ') from unnest(v_cols) k)
         || ' from jsonb_populate_record(null::' || v_rel || ', $1) r where t.ctid = $2' using v_row, v_ctid;
  end if;
  update juango_admin_undo set restored_at = now() where id = p_id;
  return 'ok';
end $$;

-- 改或刪一列。回 ok／gone（找不到）／changed（看過之後被動過）／readonly／column（有不能改的欄位）
create or replace function public.admin_data_apply(p_table text, p_key text, p_rev text, p_patch jsonb default null, p_delete boolean default false) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_rel text := public.admin_data_rel(p_table);
  v_mode text := public.admin_data_mode(p_table);
  v_ctid tid; v_row jsonb; v_set text; v_children jsonb;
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

  if p_delete and p_table <> 'auth.users' then
    v_children := public.admin_data_children(to_regclass(v_rel), v_row);
    if jsonb_array_length(v_children) > 5000 then return 'toomany'; end if;   -- 備份不了就不刪
  end if;
  perform public.admin_data_save(p_table, case when p_delete then 'DELETE' else 'UPDATE' end, v_row,
    case when not p_delete then array(select jsonb_object_keys(p_patch)) end, v_children);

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
  public.admin_data_apply(text, text, text, jsonb, boolean), public.admin_data_children(regclass, jsonb, int),
  public.admin_data_save(text, text, jsonb, text[], jsonb), public.admin_data_put(regclass, jsonb, boolean),
  public.admin_data_insert(text, jsonb), public.admin_data_restore(bigint) from public, anon, authenticated;
grant execute on function public.admin_data_tables(), public.admin_data_rows(text, int, int, text),
  public.admin_data_row(text, text), public.admin_data_apply(text, text, text, jsonb, boolean),
  public.admin_data_insert(text, jsonb), public.admin_data_restore(bigint) to service_role;
