-- 雲端 AI 的共用快取：同一個單字的解釋和例句只向 AI 要一次，之後直接讀資料庫。
-- 只有 Edge Function（service role）能讀寫，App 不能直接改，避免有人塞假內容。不記是誰查的。整個檔可以重跑。
create table if not exists public.juango_ai_cache (
  key        text primary key,
  result     jsonb not null,
  created_at timestamptz not null default now()
);
alter table public.juango_ai_cache enable row level security;
revoke all on public.juango_ai_cache from anon, authenticated;
comment on table public.juango_ai_cache is '雲端 AI 的單字解釋和例句快取（所有 Pro 使用者共用）';

-- 命中快取不扣次數，但仍然只給 Pro
create or replace function public.ai_cache_get(p_user uuid, p_keys text[]) returns jsonb
language sql security definer set search_path = public as $$
  select case when has_pro(p_user)
    then coalesce((select jsonb_object_agg(key, result) from juango_ai_cache where key = any(p_keys)), '{}'::jsonb)
  end
$$;
revoke all on function public.ai_cache_get(uuid, text[]) from public, anon, authenticated;
grant execute on function public.ai_cache_get(uuid, text[]) to service_role;

create or replace function public.ai_cache_put(p_entries jsonb) returns void
language sql security definer set search_path = public as $$
  insert into juango_ai_cache (key, result) select key, value from jsonb_each(p_entries)
  on conflict (key) do nothing
$$;
revoke all on function public.ai_cache_put(jsonb) from public, anon, authenticated;
grant execute on function public.ai_cache_put(jsonb) to service_role;
