// 後台資料編輯（63_後台資料編輯.sql 和 functions/admin-data）。SQL 用 PGlite 跑，設定方法見 store-sql.test.ts。
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { handle } from "../admin-data/handler.ts";
import type { Db } from "../_shared/db.ts";

const path = process.env.PGLITE, skip = path ? false : "沒設 PGLITE";
const sql = readFileSync(new URL("../../63_後台資料編輯.sql", import.meta.url), "utf8");
const A = "00000000-0000-0000-0000-00000000000a", B = "00000000-0000-0000-0000-00000000000b";

async function setup() {
  const { PGlite } = await import(pathToFileURL(path!).href);
  const pg = new PGlite();
  await pg.exec(`
    create role anon; create role authenticated; create role service_role; create schema auth; create schema storage;
    create table auth.users (id uuid primary key, email text, encrypted_password text, email_confirmed_at timestamptz, banned_until timestamptz, created_at timestamptz default now());
    create table storage.objects (id uuid primary key default gen_random_uuid(), bucket_id text, name text, metadata jsonb, created_at timestamptz default now(), unique (bucket_id, name));
    create table auth.identities (id int primary key, user_id uuid references auth.users on delete cascade);
    create table public.scores (user_id uuid references auth.users on delete cascade, season text, rating int, tags text[], extra jsonb, note text, at timestamptz, primary key (user_id, season));
    create table public.phones (id int generated always as identity primary key, user_id uuid references auth.users on delete cascade, token text, platform text);
    create table public.hits (ip_hash text, at timestamptz);
    create table public.juango_announcements (id int primary key, audience text);
    insert into auth.users (id, email, encrypted_password) values ('${A}', 'a@x', 'SECRETPW'), ('${B}', 'b@x', 'SECRETPW2');
    insert into auth.identities values (1, '${A}');
    insert into scores values ('${A}', 's1', 1200, '{x}', '{"k":1}', 'old', now()), ('${B}', 's1', 1500, null, null, repeat('長', 30000), now());
    insert into phones (user_id, token, platform) values ('${A}', 'SECRETTOKEN', 'ios');
    insert into hits values ('h', now());
    insert into juango_announcements values (1, 'dev');
    insert into storage.objects (bucket_id, name, metadata) values ('b', 'f.apk', '{}');`);
  await pg.exec(sql); await pg.exec(sql);   // 可重跑
  const one = async (q: string, p: unknown[] = []) => ((await pg.query(q, p)).rows[0] as any)?.x;
  const rows = (t: string, search = "") => one("select admin_data_rows($1, 25, 0, $2) x", [t, search]);
  const row = (t: string, key: string) => one("select admin_data_row($1, $2) x", [t, key]);
  const apply = (t: string, key: string, rev: string, patch: unknown, del = false) =>
    one("select admin_data_apply($1, $2, $3, $4::jsonb, $5) x", [t, key, rev, patch == null ? null : JSON.stringify(patch), del]);
  return { pg, one, rows, row, apply };
}

test("讀：每張表都在，權杖和密碼不送出，長的值截斷", { skip }, async () => {
  const { one, rows, row } = await setup();
  const tables = await one("select admin_data_tables() x");
  const mode = Object.fromEntries(tables.map((t: any) => [t.table, t.mode]));
  assert.deepEqual([mode["auth.users"], mode.scores, mode.hits, mode.juango_announcements, mode["storage.objects"], mode.juango_admin_undo],
    ["full", "full", "read", "delete", "delete", "read"]);
  const all = JSON.stringify([await rows("auth.users"), await rows("phones")]);
  assert.ok(!/SECRET/.test(all));
  assert.equal((await rows("phones", "SECRETTOKEN")).total, 0);          // 搜尋也碰不到
  assert.equal((await rows("scores", "1500")).total, 1);
  const long = (await rows("scores", "1500")).rows[0];
  assert.deepEqual(long.cut, ["note"]);
  assert.ok(long.v.note.length < 250);
  const full = await row("scores", long.key);
  assert.deepEqual([full.rev, full.cut], [long.rev, ["note"]]);          // 清單和單列的 rev 一樣
  await assert.rejects(rows("pg_authid"), /unknown table/);
  await assert.rejects(rows("auth.identities"), /unknown table/);
});

test("改：複合主鍵、陣列、jsonb、時間、空值；看過之後被改過就擋", { skip }, async () => {
  const { pg, one, rows, row, apply } = await setup();
  const r = (await rows("scores", "old")).rows[0];
  assert.equal(await apply("scores", r.key, r.rev, { rating: "1300", tags: ["y", "z"], extra: { n: [1] }, note: null, at: "2026-01-02T03:04:05+08:00" }), "ok");
  const got = (await pg.query("select rating, tags, extra, note, at = '2026-01-02T03:04:05+08:00'::timestamptz as t from scores where user_id = $1", [A])).rows[0];
  assert.deepEqual(got, { rating: 1300, tags: ["y", "z"], extra: { n: [1] }, note: null, t: true });
  assert.equal(await apply("scores", r.key, r.rev, { rating: "1" }), "changed");       // 舊的 rev
  const now = await row("scores", r.key);                                              // key 不因修改而變
  assert.equal(await apply("scores", r.key, now.rev, { user_id: B }), "column");       // 主鍵不能改
  assert.equal(await apply("scores", r.key, now.rev, { nope: 1 }), "column");
  await assert.rejects(apply("scores", r.key, now.rev, { rating: "很高" }));
  assert.equal(await one("select old->>'rating' x from juango_admin_undo where op = 'UPDATE' order by id limit 1"), "1200");

  const u = (await rows("auth.users", "a@x")).rows[0];
  assert.equal(await apply("auth.users", u.key, u.rev, { email: "c@x" }), "column");
  assert.equal(await apply("auth.users", u.key, u.rev, { email_confirmed_at: "2026-01-01T00:00:00Z" }), "ok");
  const p = (await rows("phones")).rows[0];
  assert.equal(await apply("phones", p.key, p.rev, { id: "9" }), "column");
});

test("刪：先看得到連帶刪什麼；帳號只留 id；不能改的表擋住", { skip }, async () => {
  const { one, rows, row, apply } = await setup();
  const u = (await rows("auth.users", "a@x")).rows[0];
  const cascade = (await row("auth.users", u.key)).cascade.map((c: any) => [c.table, c.rows, c.effect]).sort();
  assert.deepEqual(cascade, [["phones", 1, "一起刪掉"], ["scores", 1, "一起刪掉"]]);
  assert.equal(await apply("auth.users", u.key, u.rev, null, true), "ok");
  assert.equal(await one("select count(*)::int x from scores"), 1);
  assert.deepEqual(await one("select old x from juango_admin_undo"), { id: A });
  assert.equal(await apply("auth.users", u.key, u.rev, null, true), "gone");

  const n = (await rows("juango_announcements")).rows[0];
  assert.equal(await apply("juango_announcements", n.key, n.rev, { audience: "all" }), "readonly");
  assert.equal(await apply("juango_announcements", n.key, n.rev, null, true), "ok");
  assert.equal((await rows("hits")).rows[0].key, null);
  assert.equal(await apply("hits", "x", "y", null, true), "readonly");
  const f = (await rows("storage.objects")).rows[0];
  assert.equal(await apply("storage.objects", f.key, f.rev, null, true), "readonly");
});

test("備份裡的權杖後台看不到，但有留著", { skip }, async () => {
  const { one, rows, row, apply } = await setup();
  const p = (await rows("phones")).rows[0];
  assert.equal(await apply("phones", p.key, p.rev, null, true), "ok");
  const undo = (await rows("juango_admin_undo")).rows[0];
  assert.ok(!/SECRETTOKEN/.test(JSON.stringify([undo, await row("juango_admin_undo", undo.key)])));
  assert.equal((await rows("juango_admin_undo", "SECRETTOKEN")).total, 0);
  assert.equal(undo.v.old.platform, "ios");
  assert.equal(await one("select old_token->>'token' x from juango_admin_undo"), "SECRETTOKEN");
});

test("只有 service_role 能叫", { skip }, async () => {
  const { pg } = await setup();
  const rows = (await pg.query(`select proname, has_function_privilege('anon', oid, 'execute') a, has_function_privilege('authenticated', oid, 'execute') b
    from pg_proc where proname like 'admin\\_data\\_%'`)).rows as any[];
  assert.ok(rows.length >= 8);
  assert.deepEqual(rows.filter((r) => r.a || r.b), []);
  assert.equal(((await pg.query("select has_table_privilege('anon', 'public.juango_admin_undo', 'select') x")).rows[0] as any).x, false);
});

test("函式：密碼錯不查；檔案走 Storage API；資料庫的錯誤講出來", async () => {
  const calls: any[] = [], removed: any[] = [];
  const db = {
    async rpc(fn: string, a: any) {
      calls.push([fn, a]);
      if (fn === "beta_rate_hit") return { data: true, error: null };
      if (fn === "admin_data_row") return { data: { rev: "r1", v: { bucket_id: "b", name: "f.apk" } }, error: null };
      if (fn === "admin_data_apply") return a.p_table === "boom" ? { data: null, error: { message: "violates foreign key" } } : { data: "changed", error: null };
      return { data: [], error: null };
    },
    async removeFrom(b: string, p: string[]) { removed.push([b, p]); },
  } as unknown as Db;
  // 兩台裝置：第二台綁定，第一台沒有
  const pair = () => crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
  const pub = async (k: CryptoKeyPair) => Buffer.from(await crypto.subtle.exportKey("raw", k.publicKey)).toString("base64");
  const dev = await pair(), bio = await pair(), stranger = await pair();
  const bound = `${await pub(await pair())}:${await pub(await pair())}, ${await pub(dev)}:${await pub(bio)}`;
  const go = async (b: any, key = "k".repeat(20), o: { by?: CryptoKeyPair | null; ago?: number; swap?: string; keys?: string } = {}) => {
    const raw = JSON.stringify(b), ts = String(Math.floor(Date.now() / 1000) - (o.ago ?? 0));
    const by = o.by === undefined ? (["tables", "rows", "row"].includes(b.action) ? dev : bio) : o.by;
    const sig = by ? Buffer.from(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, by.privateKey, new TextEncoder().encode(`admin-data\n${ts}\n${raw}`))).toString("base64") : "";
    const r = await handle(new Request("https://x/admin-data", { method: "POST", headers: { "x-admin-key": key, "x-admin-ts": ts, "x-admin-sig": sig, "content-type": "application/json" }, body: o.swap ?? raw }), db,
      (k) => k === "BETA_ADMIN_KEY" ? "k".repeat(20) : k === "ADMIN_DEVICE_KEYS" ? o.keys ?? bound : undefined);
    return { status: r.status, ...(await r.json()) };
  };
  const reads = () => calls.filter(([fn]) => fn.startsWith("admin_data")).length;
  assert.equal((await go({ action: "tables" }, "wrong")).status, 401);
  const del = { action: "delete", table: "scores", key: "a", rev: "r" };
  const k = "k".repeat(20);
  assert.equal((await go({ action: "tables" }, k, { by: null })).error, "device");                       // 只有密碼
  assert.equal((await go({ action: "tables" }, k, { by: stranger })).error, "device");                   // 沒綁定的裝置
  assert.equal((await go({ action: "tables" }, k, { ago: 300 })).error, "device");                       // 舊的簽名
  assert.equal((await go(del, k, { by: dev })).error, "device");                                         // 沒刷臉不能刪
  assert.equal((await go({ action: "tables" }, k, { swap: JSON.stringify({ action: "tables", x: 1 }) })).error, "device");   // 內容被換掉
  assert.equal((await go({ action: "tables" }, k, { swap: JSON.stringify(del) })).error, "device");
  assert.equal((await go({ action: "tables" }, k, { keys: "" })).error, "config");
  assert.equal(reads(), 0);
  assert.equal((await go({ action: "tables" })).ok, true);
  assert.equal((await go({ action: "delete", table: "storage.objects", key: "a", rev: "old" })).status >= 400, true);
  assert.equal(removed.length, 0);
  assert.equal((await go({ action: "delete", table: "storage.objects", key: "a", rev: "r1" })).ok, true);
  assert.deepEqual(removed, [["b", ["f.apk"]]]);
  assert.match((await go({ action: "update", table: "scores", key: "a", rev: "r", patch: { rating: "1" } })).message, /已有其他變更/);
  assert.match((await go({ action: "delete", table: "boom", key: "a", rev: "r" })).message, /violates foreign key/);
  assert.equal((await go({ action: "update", table: "scores", key: "a", rev: "r" })).status >= 400, true);   // 沒給 patch
  await go({ action: "update", table: "scores", key: "a", rev: "r", patch: { note: "長".repeat(20000) } });
  assert.equal(calls.at(-1)[1].p_patch.note.length, 20000);
});

test("新增：只收能填的欄位，沒填的用預設值；帳號和公告不能加", { skip }, async () => {
  const { pg, one, rows } = await setup();
  const insert = (t: string, v: unknown) => one("select admin_data_insert($1, $2::jsonb) x", [t, JSON.stringify(v)]);
  const cols = Object.fromEntries((await rows("scores")).cols.map((c: any) => [c.name, [c.insert, c.required]]));
  assert.deepEqual([cols.user_id, cols.season, cols.rating], [[true, true], [true, true], [true, false]]);
  assert.equal(await insert("scores", { user_id: A, season: "s2", tags: ["x"] }), "ok");
  assert.deepEqual((await pg.query("select rating, tags from scores where season = 's2'")).rows[0], { rating: null, tags: ["x"] });
  await assert.rejects(insert("scores", { user_id: A, season: "s2" }), /duplicate/);
  assert.equal(await insert("scores", { nope: 1 }), "column");
  assert.equal(await insert("scores", {}), "column");
  assert.equal(await insert("phones", { id: 9, platform: "ios" }), "column");      // 自動編號
  assert.equal(await insert("phones", { token: "x" }), "column");                  // 權杖
  assert.equal(await insert("phones", { platform: "ios" }), "ok");
  for (const t of ["auth.users", "juango_announcements", "storage.objects", "juango_admin_undo"]) assert.equal(await insert(t, { id: 5 }), "readonly", t);
});

test("還原：改的只放回那幾欄；刪的連帶一起回來；還原過、已經存在、救不回來的講清楚", { skip }, async () => {
  const { pg, one, rows, row, apply } = await setup();
  const restore = (id: number) => one("select admin_data_restore($1) x", [id]);
  const last = () => one("select max(id)::int x from juango_admin_undo");
  const r = (await rows("scores", "old")).rows[0];
  await apply("scores", r.key, r.rev, { rating: "1", note: null });
  const first = await last();
  await pg.exec(`update scores set season = 's1', tags = '{later}' where user_id = '${A}'`);   // 之後別的地方改的，還原不能蓋掉
  assert.equal(await restore(first), "ok");
  assert.deepEqual((await pg.query("select rating, note, tags from scores where user_id = $1", [A])).rows[0], { rating: 1200, note: "old", tags: ["later"] });
  assert.equal(await restore(first), "restored");
  assert.equal(await restore(await last()), "ok");                                 // 還原也能再還原
  assert.equal(await one("select rating x from scores where user_id = $1", [A]), 1);

  // 三層：群組 → 清單 → 單字，權杖也要回來
  await pg.exec(`create table g (id uuid primary key, name text);
    create table gl (id bigint generated always as identity primary key, g uuid references g on delete cascade, token text);
    create table gw (l bigint references gl on delete cascade, term text, primary key (l, term));
    insert into g values ('${B}', '群'); insert into gl (g, token) values ('${B}', 'SECRETX'), ('${B}', 'SECRETY');
    insert into gw select id, t from gl, unnest(array['a','b']) t`);
  const g = (await rows("g")).rows[0];
  assert.equal(await apply("g", g.key, g.rev, null, true), "ok");
  assert.equal(await one("select count(*)::int x from gw"), 0);
  const undo = (await rows("juango_admin_undo")).rows[0];
  assert.ok(!/SECRET/.test(JSON.stringify([undo, await row("juango_admin_undo", undo.key)])));
  assert.equal(await restore(undo.v.id), "ok");
  assert.deepEqual([await one("select count(*)::int x from gw"), await one("select string_agg(token, ',' order by id) x from gl")], [4, "SECRETX,SECRETY"]);
  const p = (await rows("phones")).rows[0];
  await apply("phones", p.key, p.rev, null, true);
  const pid = await last();
  await pg.exec(`insert into phones (id, platform) overriding system value values (${p.v.id}, 'x')`);
  assert.equal(await restore(pid), "exists");

  const u = (await rows("auth.users", "a@x")).rows[0];
  await apply("auth.users", u.key, u.rev, { banned_until: "2030-01-01T00:00:00Z" });
  assert.equal(await restore(await last()), "ok");
  assert.equal(await one("select banned_until x from auth.users where id = $1", [A]), null);
  const v = (await rows("auth.users", "a@x")).rows[0];
  await apply("auth.users", v.key, v.rev, null, true);
  assert.equal(await restore(await last()), "norestore");
  assert.equal(await one("select children_token x from juango_admin_undo order by id desc limit 1"), null);   // 刪帳號不留資料
  assert.equal(await restore(9999), "gone");
});

test("帳號：送、延長、收回 Pro；停用會登出；只通知一個人", { skip }, async () => {
  const { pg, one } = await setup();
  await pg.exec(`alter table juango_announcements add column title text, add column body text, add column target_user uuid; alter table juango_announcements alter id add generated always as identity;
    select setval(pg_get_serial_sequence('juango_announcements', 'id'), 5);
    create table entitlements (user_id uuid references auth.users on delete cascade, entitlement text, source text, status text, expires_at timestamptz, updated_at timestamptz default now(), primary key (user_id, entitlement));
    create table bought (user_id uuid, until timestamptz);
    create function juango_pro_expires_at(u uuid) returns timestamptz language sql stable as $$ select greatest((select until from bought where user_id = u), (select expires_at from entitlements where user_id = u and status = 'active')) $$;
    create table auth.sessions (user_id uuid); insert into auth.sessions values ('${A}'), ('${B}');
    create table user_subscriptions (id bigint generated always as identity, user_id uuid, product_id text, platform text, kind text, status text, purchased_at timestamptz, expires_at timestamptz, sandbox boolean, price numeric, offer_code text);
    insert into user_subscriptions (user_id, product_id, platform, kind, status, purchased_at) values ('${A}', 'juango.pass_180', 'app_store', 'prepaid', 'active', '2026-12-01'), ('${A}', 'juango.tip.mars', 'app_store', 'tip', 'refunded', '2026-12-05'), ('${B}', 'juango.tip.mars', 'app_store', 'tip', 'active', '2026-12-05');
    create table juango_dev_testers (user_id uuid); insert into juango_dev_testers values ('${B}');
    create table juango_battle_queue (user_id uuid); create table juango_push_tokens (user_id uuid); insert into juango_push_tokens values ('${A}'), ('${A}')`);
  const more = readFileSync(new URL("../../64_後台帳號操作.sql", import.meta.url), "utf8");
  await pg.exec(more); await pg.exec(more);
  const seen = await one("select admin_person_more($1) x", [A]);
  assert.deepEqual(seen.bought.map((x: any) => [x.product, x.status]), [["juango.tip.mars", "refunded"], ["juango.pass_180", "active"]]);   // 只有自己的，新的在前
  assert.equal(await one("select admin_person_more('00000000-0000-0000-0000-0000000000ff') x"), null);
  assert.deepEqual([await one("select has_function_privilege('anon', 'admin_person_more(uuid)', 'execute') x"), await one("select has_function_privilege('authenticated', 'admin_person_more(uuid)', 'execute') x")], [false, false]);
  const pro = (u: string, d: string | null) => one("select admin_pro_set($1, $2) x", [u, d]);
  const day = (n: number) => new Date(Date.now() + n * 864e5).toISOString();
  assert.equal(await pro(A, null), "none");
  assert.equal(await pro(A, day(30)), "ok");
  assert.equal(await pro(A, day(60)), "ok");
  assert.equal(await one("select (expires_at > now() + interval '59 days' and source = 'promo') x from entitlements"), true);
  assert.equal(await pro(A, null), "ok");
  assert.equal(await one("select juango_pro_expires_at($1) x", [A]), null);
  await pg.exec(`insert into bought values ('${A}', now() + interval '1 year')`);
  assert.equal(await pro(A, null), "paid");
  await assert.rejects(pro(A, day(-1)), /現在之後/);
  assert.equal(await pro("00000000-0000-0000-0000-0000000000ff", day(1)), "gone");
  assert.equal(await one("select admin_data_restore(max(id)) x from juango_admin_undo where tbl = 'entitlements'"), "ok");

  const ban = (u: string, x: boolean) => one("select admin_account_ban($1, $2) x", [u, x]);
  assert.equal(await ban(B, true), "dev");
  assert.equal(await ban(A, true), "ok");
  assert.deepEqual([await one("select banned_until > now() + interval '90 years' x from auth.users where id = $1", [A]), await one("select count(*)::int x from auth.sessions")], [true, 1]);
  assert.equal(await ban(A, false), "ok");
  assert.equal(await one("select banned_until x from auth.users where id = $1", [A]), null);

  assert.equal(await one("select admin_notify($1, '標題', '內容') x", [A]), 2);
  assert.deepEqual((await pg.query("select audience, target_user from juango_announcements where title is not null")).rows, [{ audience: "all", target_user: A }]);
  assert.equal(await one("select admin_notify($1, '標題', '內容') x", [B]), 0);
  assert.equal(await one("select count(*)::int x from juango_announcements where title is not null"), 1);
  const open = (await pg.query("select proname from pg_proc where proname in ('admin_pro_set', 'admin_account_ban', 'admin_notify') and (has_function_privilege('anon', oid, 'execute') or has_function_privilege('authenticated', oid, 'execute'))")).rows;
  assert.deepEqual(open, []);
});

test("函式：新的動作都要 Face ID 金鑰，內容不對不會叫到資料庫", async () => {
  const calls: any[] = [], logs: any[] = [];
  const db = { async rpc(fn: string, a: any) { if (fn === "beta_rate_hit") return { data: true, error: null }; if (fn === "adm_log") { logs.push([a.p_username, a.p_action, a.p_target]); return { data: null, error: null }; } calls.push(fn); return { data: fn === "admin_notify" ? 0 : fn === "admin_pro_set" ? "paid" : "ok", error: null }; } } as unknown as Db;
  const pair = () => crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
  const pub = async (k: CryptoKeyPair) => Buffer.from(await crypto.subtle.exportKey("raw", k.publicKey)).toString("base64");
  const dev = await pair(), bio = await pair(), keys = `${await pub(dev)}:${await pub(bio)}`, key = "k".repeat(20);
  const go = async (b: any, by = bio) => {
    const raw = JSON.stringify(b), ts = String(Math.floor(Date.now() / 1000));
    const sig = Buffer.from(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, by.privateKey, new TextEncoder().encode(`admin-data\n${ts}\n${raw}`))).toString("base64");
    const r = await handle(new Request("https://x/", { method: "POST", headers: { "x-admin-key": key, "x-admin-ts": ts, "x-admin-sig": sig, "content-type": "application/json" }, body: raw }), db, (k) => k === "BETA_ADMIN_KEY" ? key : k === "ADMIN_DEVICE_KEYS" ? keys : undefined);
    return await r.json() as any;
  };
  const good = [{ action: "insert", table: "t", values: { a: 1 } }, { action: "restore", id: 1 }, { action: "pro", user: A, until: null }, { action: "ban", user: A, banned: true }];
  for (const b of [...good, { action: "notify", user: A, title: "a", body: "b" }, { action: "別的" }]) assert.equal((await go(b, dev)).error, "device", b.action);
  assert.deepEqual(calls, []);
  for (const b of good) assert.equal((await go(b)).ok, true, b.action);
  assert.deepEqual(logs, [["admin", "data_insert", "t"], ["admin", "data_restore", "1"], ["admin", "data_pro:no", A], ["admin", "data_ban", A]]);   // 做成的才記
  assert.equal((await go(good[2])).paid, true);
  assert.match((await go({ action: "notify", user: A, title: "a", body: "b" })).message, /沒有開啟通知/);
  calls.length = 0;
  for (const b of [{ action: "pro", user: A }, { action: "pro", user: A, until: "亂寫" }, { action: "pro", user: "x", until: null }, { action: "ban", user: A }, { action: "restore", id: "1" }, { action: "insert", table: "t", values: [] },
    { action: "notify", user: A, title: "", body: "b" }, { action: "notify", user: A, title: "［名稱］", body: "b" }]) assert.equal((await go(b)).error, "invalid", JSON.stringify(b));
  assert.deepEqual(calls, []);
});
