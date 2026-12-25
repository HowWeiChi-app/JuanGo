// 監控後台的 SQL（57）：AI 用量看新的每日格式。用 PGlite 跑，設定方法見 store-sql.test.ts。
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

const path = process.env.PGLITE, skip = path ? false : "沒設 PGLITE";
const file = (f: string) => readFileSync(new URL(`../../${f}`, import.meta.url), "utf8");
const uid = (n: number) => `00000000-0000-0000-0000-${String(n).padStart(12, '0')}`;

test("AI 用量：今日、本週、本月分開算；上限跟著 ai_limits；舊的每月紀錄只算本月", { skip }, async () => {
  const { PGlite } = await import(pathToFileURL(path!).href);
  const pg = new PGlite();
  const quota = file("50_AI額度.sql"), fn = (n: string) => { const i = quota.indexOf(`create or replace function public.${n}(`); assert.ok(i >= 0, n); return quota.slice(i, quota.indexOf("$$;", quota.indexOf("$$", i) + 2) + 3); };
  await pg.exec(`
    create role anon; create role authenticated; create role service_role; create schema auth;
    create table auth.users (id uuid primary key, email text, created_at timestamptz default now(), last_sign_in_at timestamptz, banned_until timestamptz);
    create table entitlements (user_id uuid, entitlement text, status text, expires_at timestamptz); create table juango_push_tokens (user_id uuid);
    create table juango_nickname_reports (nickname text, status text);
    create table juango_battle_players (user_id uuid primary key, name text, pid text, placed_level int, games int, wins int, losses int, draws int, ranked_locked boolean default false, ranked_lock_reason text);
    create table juango_battle_name_history (user_id uuid, name text, until timestamptz);
    create table juango_battle_ratings (user_id uuid, season text, rating int, games int, wins int, losses int, draws int);
    create table juango_dev_testers (user_id uuid, note text); create table juango_user_backups (user_id uuid, updated_at timestamptz);
    create table juango_battle_matches (created_at timestamptz, status text, p1_seen timestamptz, p2_seen timestamptz, p2 uuid, bot_name text);
    create table juango_ai_cache (created_at timestamptz);
    create table juango_ai_usage (user_id uuid, month text, calls int, micros int not null default 0, primary key (user_id, month));
    create table juango_word_reports (status text); create table juango_dev_reports (created_at timestamptz, done_at timestamptz); create table contact_messages (created_at timestamptz, done_at timestamptz);
    create table user_subscriptions (status text); create table juango_book_submissions (status text); create table juango_name_checks (text text, verdict text);
    create function name_scan_sources() returns table (kind text, text text) language sql as $$ select '群組', '還在用' $$;
    create table promo_claims (status text); create table beta_applicants (app text, pro_granted_at timestamptz, ignored_at timestamptz);
    create function battle_season() returns text language sql as $$ select 's' $$;
    create function gos_pro_expires_at(u uuid) returns timestamptz language sql as $$ select null::timestamptz $$;
    create function juango_pro_expires_at(u uuid) returns timestamptz language sql as $$ select null::timestamptz $$;
    create schema 管理; ${file("68_後台設定.sql")}
    ${fn("ai_word_micros")} ${fn("ai_limits")} ${fn("ai_used")}
    set check_function_bodies = off;`);
  await pg.exec(file("57_監控後台.sql")); await pg.exec(file("57_監控後台.sql"));
  await pg.exec(`
    insert into auth.users (id, email) values ('${uid(1)}', 'a@x'), ('${uid(2)}', 'b@x'), ('${uid(3)}', 'c@x');
    insert into juango_battle_players (user_id, name, pid) values ('${uid(1)}', '甲', 'aa');
    insert into juango_ai_usage select '${uid(1)}', to_char(now() at time zone 'Asia/Taipei', 'YYYY-MM-DD'), 85, 4782;
    insert into juango_ai_usage select '${uid(2)}', to_char(now() at time zone 'Asia/Taipei', 'YYYY-MM'), 74, 0;
    insert into juango_ai_usage values ('${uid(3)}', '2020-01', 9, 0);
    insert into juango_book_submissions values ('pending'), ('approved');
    insert into juango_name_checks values ('a', 'unsure'), ('還在用', 'bad'), ('換掉了', 'bad'), ('b', 'ok');
    insert into juango_battle_name_history values ('${uid(1)}', '舊名', now() - interval '1 day'), ('${uid(1)}', '甲', now()), ('${uid(2)}', '別人的', now());`);
  const one = async (q: string) => ((await pg.query(`select ${q} x`)).rows[0] as any).x;
  // 額度設成 0 也不能壞掉
  await one("adm_setting_save('ai_day', 0)"); assert.equal((await one("juango_monitor_api_usage(25, 0)")).rows.length, 2); await one("adm_setting_save('ai_day', 100)");
  const d = await one("juango_monitor_api_usage(25, 0)");
  assert.deepEqual([d.total, d.total_calls, d.today_calls, d.week_calls, d.day_limit, d.week_limit, d.near_quota_users, d.over_quota_users], [2, 159, 4782, 4782, 5625, 28125, 1, 0]);
  assert.deepEqual(d.rows.map((r: any) => [r.email, r.calls, r.day_used, r.week_used, r.day_percent, r.week_percent]), [["a@x", 85, 4782, 4782, 85, 17], ["b@x", 74, 0, 0, 0, 0]]);
  // 使用者名單照本季積分排，沒積分的排後面
  await pg.exec(`insert into juango_battle_ratings (user_id, season, rating) values ('${uid(2)}', 's', 1500), ('${uid(1)}', 's', 1200), ('${uid(3)}', 'old', 9999);`);
  assert.deepEqual((await one("juango_monitor_players(25, 0, '')")).rows.map((r: any) => [r.email, r.rating]), [["b@x", 1500], ["a@x", 1200], ["c@x", null]]);
  assert.deepEqual((await one("juango_monitor_players(1, 1, '')")).rows.map((r: any) => r.email), ["a@x"]);   // 分頁照同一個順序
  const p = await one("juango_monitor_players(25, 0, 'a@')");
  assert.deepEqual(p.rows[0].old_names, ["舊名"]);   // 現在用的不列、別人的不混進來
  assert.deepEqual([p.total, p.rows[0].ai_calls_month, p.rows[0].ai_day_used, p.rows[0].ai_week_used, p.ai_day_limit], [1, 85, 4782, 4782, 5625]);
  const s = await one("juango_monitor_stats()");
  assert.deepEqual([s.nicknames_pending, s.dev_reports_pending, s.contact_pending], [0, 0, 0]);
  assert.deepEqual([p.rows[0].user_id, p.rows[0].banned, p.rows[0].phones, p.rows[0].gift_until], [uid(1), false, 0, null]);
  assert.equal(s.names_unsure, 2);   // 不確定的＋判定不雅但還有人在用的
  assert.deepEqual([s.ai_calls_month, s.ai_calls_today, s.books_pending, s.beta_waiting], [159, 85, 1, 0]);
  await assert.rejects(pg.exec("set role authenticated; select juango_monitor_stats()"), /permission denied/);
});

test("總覽：付費人數算人不算筆，贊助、過期、退款不算，180 天會接續；近期使用人數", { skip }, async () => {
  const { PGlite } = await import(pathToFileURL(path!).href);
  const pg = new PGlite();
  await pg.exec(`create role anon; create role authenticated; create role service_role;
    create table entitlements (user_id uuid, entitlement text, status text, expires_at timestamptz);
    create table user_subscriptions (id bigserial, user_id uuid, product_id text, kind text, status text, purchased_at timestamptz, expires_at timestamptz, days int, sandbox boolean, price numeric, offer_code text);
    create table juango_online (user_id uuid, seen_at timestamptz); create table juango_user_backups (user_id uuid, updated_at timestamptz); create table juango_push_tokens (user_id uuid, updated_at timestamptz);
    create function juango_monitor_stats() returns jsonb language sql as $$ select '{"users_total": 9}'::jsonb $$;`);
  const s12 = file("12_訂閱.sql"), at = s12.indexOf("create or replace function public.juango_pro_passes(");
  await pg.exec(s12.slice(at, s12.indexOf("end $$;", at) + 7));
  await pg.exec(file("70_後台統計.sql")); await pg.exec(file("70_後台統計.sql"));
  const buy = (n: number, kind: string, status: string, ago: number, o: { left?: number; days?: number; sandbox?: boolean; price?: number | null; code?: string } = {}) => pg.query(
    "insert into user_subscriptions (user_id, kind, status, purchased_at, expires_at, days, sandbox, price, offer_code) values ($1, $2, $3, now() - make_interval(days => $4), now() + make_interval(days => $5), $6, $7, $8, $9)",
    [uid(n), kind, status, ago, o.left ?? null, o.days ?? null, o.sandbox ?? null, o.price === undefined ? 9 : o.price, o.code ?? null]);
  await buy(1, "renewing", "active", 3, { left: 20 }); await buy(1, "prepaid", "active", 1, { days: 180 }); await buy(1, "prepaid", "active", 1, { days: 180 });   // 同一個人
  await buy(2, "tip", "active", 1); await buy(3, "renewing", "canceled", 30, { left: 5 }); await buy(4, "renewing", "canceled", 30, { left: -1 });
  await buy(5, "prepaid", "active", 300, { days: 180 }); await buy(5, "prepaid", "active", 290, { days: 180 });   // 接續到第 360 天
  await buy(6, "prepaid", "active", 200, { days: 180 }); await buy(7, "prepaid", "refunded", 1, { days: 180 });
  await buy(8, "prepaid", "active", 1, { days: 180, sandbox: true }); await buy(8, "renewing", "active", 1, { left: 1, sandbox: true });   // TestFlight
  await buy(9, "prepaid", "active", 1, { days: 180, sandbox: false, code: "XMAS" }); await buy(10, "prepaid", "active", 1, { days: 180, price: 0 });   // 兌換碼
  await buy(5, "prepaid", "active", 1, { days: 180, code: "XMAS" });   // 付過錢也兌換過：兩邊都算
  await buy(13, "prepaid", "active", 200, { days: 180 }); await pg.query("insert into entitlements values ($1, 'juango_pro', 'active', now() - interval '100 days')", [uid(13)]);   // 接在送的後面，還在用
  await buy(11, "renewing", "active", 1, { left: 6, price: 0 }); await buy(12, "prepaid", "active", 1, { days: 180, price: null }); await buy(3, "renewing", "active", 1, { left: 9, code: "HALF" });   // 試用；沒記到；用碼續訂但有付錢
  await pg.exec(`insert into juango_online values ('${uid(1)}', now()), ('${uid(2)}', now() - interval '40 days'); insert into juango_user_backups values ('${uid(1)}', now()), ('${uid(2)}', now() - interval '9 days')`);
  const d = ((await pg.query("select admin_stats() x")).rows[0] as any).x;
  assert.deepEqual(d, { users_total: 9, paid_people: 4, paid_renewing: 2, paid_pass: 3, code_people: 3, test_people: 1, trial_people: 1, unknown_people: 1, active_7d: 1, active_30d: 2 });
  await assert.rejects(pg.exec("set role authenticated; select admin_stats()"), /permission denied/);
});

test("每日趨勢：沒紀錄的日子補 0、照台灣日期；資料庫大小一天一筆，沒記到的日子不列", { skip }, async () => {
  const { PGlite } = await import(pathToFileURL(path!).href);
  const pg = new PGlite();
  await pg.exec(`create role anon; create role authenticated; create role service_role; create schema auth; create schema cron; create schema 管理;
    create function cron.schedule(a text, b text, c text) returns bigint language sql as $$ select 1::bigint $$;
    create table auth.users (id uuid, created_at timestamptz); create table juango_battle_matches (created_at timestamptz); create table juango_ai_cache (created_at timestamptz);
    create table juango_ai_usage (user_id uuid, month text, calls int); create table 管理.ai_ledger (day date, source text, calls int, micros bigint);`);
  await pg.exec(file("71_每日趨勢.sql")); await pg.exec(file("71_每日趨勢.sql"));
  await pg.exec(`
    insert into 管理.ai_ledger select (now() at time zone 'Asia/Taipei')::date - x, s, 2, 100 from unnest(array[0, 3, 200]) x, unnest(array['words', 'names']) s;
    insert into juango_ai_usage select null, to_char(now() at time zone 'Asia/Taipei', 'YYYY-MM-DD'), 5; insert into juango_ai_usage select null, to_char(now() at time zone 'Asia/Taipei', 'YYYY-MM'), 70;
    insert into juango_battle_matches select ((now() at time zone 'Asia/Taipei')::date - 1)::timestamp at time zone 'Asia/Taipei' + interval '1 minute';   -- 台灣昨天剛過午夜
    insert into auth.users values (null, now()), (null, now() - interval '100 days');
    insert into 管理.db_daily select (now() at time zone 'Asia/Taipei')::date - 4, 111;`);
  const get = async (n: number | null) => ((await pg.query("select admin_trends($1) x", [n])).rows[0] as any).x;
  const d = await get(7), last = (k: string) => d[k].map((x: any) => x.n);
  assert.deepEqual([last("cost"), last("calls"), last("battles"), last("users"), last("cache")],
    [[0, 0, 0, 200, 0, 0, 200], [0, 0, 0, 0, 0, 0, 5], [0, 0, 0, 0, 0, 1, 0], [0, 0, 0, 0, 0, 0, 1], [0, 0, 0, 0, 0, 0, 0]]);
  assert.deepEqual([d.cost[6].calls, d.size.length, d.size[0].n, d.size[1].n > 1e6, d.tables.length > 0], [4, 2, 111, true, true]);
  assert.deepEqual([(await get(1)).users.length, (await get(999)).users.length, (await get(null)).users.length], [7, 90, 30]);
  await assert.rejects(pg.exec("set role authenticated; select admin_trends(7)"), /permission denied/);
});
