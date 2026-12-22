// 用 node 測推播公告：node --test supabase/functions/test/
// SQL 用 PGlite 跑（設定方法見 store-sql.test.ts），沒設 PGLITE 就略過那幾項。
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { run } from "../push-announce/handler.ts";
import { handle as admin } from "../beta-admin/handler.ts";
import { apns, fcm, type Notice, type Phone, type Senders, senders, SetupError } from "../push-announce/senders.ts";
import type { Db } from "../_shared/db.ts";

const notice: Notice = { id: 7, title: "標題", body: "內容", url: "https://howweichi.me/" };
const ios: Phone = { id: 1, token: "ab".repeat(32), platform: "ios", bundle: "me.howweichi.juango", sandbox: false };
const android: Phone = { id: 2, token: "x".repeat(100), platform: "android", bundle: "me.howweichi.juango", sandbox: false };
const toPem = (b: ArrayBuffer) => `-----BEGIN PRIVATE KEY-----\n${Buffer.from(b).toString("base64").replace(/(.{64})/g, "$1\n")}\n-----END PRIVATE KEY-----\n`;
const part = (jwt: string, i: number) => JSON.parse(Buffer.from(jwt.split(".")[i], "base64url").toString());

type Call = { url: string; headers: Record<string, string>; body: string };
const web = (reply: (c: Call) => [number, unknown?]) => {
  const calls: Call[] = [];
  const http = (async (url: string, init: RequestInit) => {
    const c = { url, headers: init.headers as Record<string, string>, body: String(init.body) };
    calls.push(c);
    const [status, body] = reply(c);
    return new Response(body === undefined ? null : JSON.stringify(body), { status });
  }) as unknown as typeof fetch;
  return { http, calls };
};

test("Apple：網址、標頭、簽章和內容；憑證重複使用，40 分鐘後換新", async () => {
  const k = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
  let t = 1_800_000_000_000;
  const { http, calls } = web(() => [200]);
  const send = apns(toPem(await crypto.subtle.exportKey("pkcs8", k.privateKey)), "KEY1", "TEAM1", http, () => t);
  assert.equal(await send(ios, notice), "sent");
  assert.equal(await send({ ...ios, sandbox: true }, notice), "sent");
  assert.equal(calls[0].url, `https://api.push.apple.com/3/device/${ios.token}`);
  assert.ok(calls[1].url.startsWith("https://api.sandbox.push.apple.com/"));
  assert.equal(calls[0].headers["apns-topic"], "me.howweichi.juango");
  assert.deepEqual(JSON.parse(calls[0].body), { aps: { alert: { title: "標題", body: "內容" }, sound: "default" }, announcement: 7, url: notice.url });
  const jwt = calls[0].headers.authorization.slice(7), cut = jwt.lastIndexOf(".");
  assert.deepEqual([part(jwt, 0), part(jwt, 1)], [{ alg: "ES256", kid: "KEY1" }, { iss: "TEAM1", iat: t / 1000 }]);
  assert.ok(await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, k.publicKey, Buffer.from(jwt.slice(cut + 1), "base64url"), Buffer.from(jwt.slice(0, cut))));
  assert.equal(calls[1].headers.authorization, calls[0].headers.authorization);
  t += 41 * 60_000;
  await send(ios, notice);
  assert.notEqual(calls[2].headers.authorization, calls[0].headers.authorization);
});

test("Apple：移除 App 的手機、暫時失敗、金鑰錯誤分開處理", async () => {
  const k = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
  const key = toPem(await crypto.subtle.exportKey("pkcs8", k.privateKey));
  const reply = (s: number, reason: string) => apns(key, "K", "T", web(() => [s, { reason }]).http)(ios, notice);
  assert.equal(await reply(410, "Unregistered"), "dead");
  assert.equal(await reply(400, "BadDeviceToken"), "dead");
  assert.equal(await reply(503, "ServiceUnavailable"), "failed");
  await assert.rejects(reply(403, "InvalidProviderToken"), SetupError);
});

test("Firebase：先登入再送；錯誤分類", async () => {
  const k = await crypto.subtle.generateKey({ name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" }, true, ["sign", "verify"]);
  const account = JSON.stringify({ project_id: "p1", client_email: "a@p1", private_key: toPem(await crypto.subtle.exportKey("pkcs8", k.privateKey)) });
  const make = (status: number, body: unknown = {}) => web((c) => c.url.includes("oauth2") ? [200, { access_token: "tok" }] : [status, body]);
  const ok = make(200), send = fcm(account, ok.http);
  assert.deepEqual([await send(android, notice), await send(android, notice)], ["sent", "sent"]);
  assert.equal(ok.calls.length, 3);   // 只登入一次
  const jwt = new URLSearchParams(ok.calls[0].body).get("assertion")!, cut = jwt.lastIndexOf(".");
  assert.ok(await crypto.subtle.verify("RSASSA-PKCS1-v1_5", k.publicKey, Buffer.from(jwt.slice(cut + 1), "base64url"), Buffer.from(jwt.slice(0, cut))));
  assert.equal(ok.calls[1].url, "https://fcm.googleapis.com/v1/projects/p1/messages:send");
  assert.equal(ok.calls[1].headers.authorization, "Bearer tok");
  const m = JSON.parse(ok.calls[1].body).message;
  assert.deepEqual([m.token, m.notification, m.data.url, m.android.notification.channel_id], [android.token, { title: "標題", body: "內容" }, notice.url, "announcements"]);
  assert.equal(await fcm(account, make(404).http)(android, notice), "dead");
  assert.equal(await fcm(account, make(500).http)(android, notice), "failed");
  assert.equal(await fcm(account, make(403, { error: { details: [{ errorCode: "SENDER_ID_MISMATCH" }] } }).http)(android, notice), "dead");
  await assert.rejects(fcm(account, make(403).http)(android, notice), SetupError);
});

test("沒設定金鑰就不取件", async () => {
  const db = { rpc: () => { throw new Error("不該呼叫"); } } as unknown as Db;
  assert.equal((await run(db, senders(() => undefined, fetch))).status, 500);
});

// ── 真的 SQL ────────────────────────────────────────────────────────────────
const path = process.env.PGLITE, skip = path ? false : "沒設 PGLITE";
const DEV = "00000000-0000-0000-0000-000000000001", USER = "00000000-0000-0000-0000-000000000002";

async function setup() {
  const { PGlite } = await import(pathToFileURL(path!).href);
  const pg = new PGlite();
  await pg.exec(`
    create role anon; create role authenticated; create role service_role;
    create schema auth; create table auth.users (id uuid primary key);
    create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
    create table public.juango_dev_testers (user_id uuid);
    create schema cron; create table cron.job (jobname text);
    create function cron.unschedule(n text) returns boolean language sql as $$ delete from cron.job where jobname = n; select true $$;
    create function cron.schedule(n text, s text, c text) returns bigint language sql as $$ insert into cron.job values (n); select 1::bigint $$;
    insert into auth.users values ('${DEV}'), ('${USER}'); insert into public.juango_dev_testers values ('${DEV}');`);
  const file = readFileSync(new URL("../../46_推播公告.sql", import.meta.url), "utf8").replace(/^create extension.*$/gm, "");
  await pg.exec(file); await pg.exec(file);   // 可重跑
  const db = { async rpc(fn: string, a: Record<string, unknown> = {}) {
    try {
      const names = Object.keys(a);
      const r = await pg.query(`select * from ${fn}(${names.map((n, i) => `${n} => $${i + 1}`).join(", ")})`, Object.values(a));
      return { data: r.rows, error: null };
    } catch (e) { return { data: null, error: { message: String(e) } }; }
  } } as unknown as Db;
  const register = async (token: string, platform: string, uid = "", version: string | null = null) => {
    await pg.query("select set_config('test.uid', $1, false)", [uid]);
    // 舊版 App 不帶版本
    if (version === null) await pg.query("select juango_push_register(p_token => $1, p_platform => $2, p_bundle => 'me.howweichi.juango', p_sandbox => false)", [token, platform]);
    else await pg.query("select juango_push_register($1, $2, 'me.howweichi.juango', false, $3)", [token, platform, version]);
  };
  const one = async (q: string) => (await pg.query(q)).rows[0] as Record<string, any>;
  return { pg, db, register, one };
}
const hex = (n: number) => n.toString(16).padStart(64, "0");
const gid = (n: number) => `android-${n}-`.padEnd(80, "x");

test("預設只推開發帳號；改成所有人才推給大家，而且只推一次", { skip }, async () => {
  const { pg, db, register, one } = await setup();
  await register(hex(1), "ios", DEV); await register(hex(2), "ios", USER); await register(gid(3), "android");
  const got: string[] = [];
  const send: Senders = { ios: async (p) => { got.push(p.token); return "sent"; }, android: async (p) => { got.push(p.token); return "sent"; } };
  await pg.query("insert into juango_announcements (title, body) values ('a', 'b')");
  assert.equal(await (await run(db, send)).text(), "sent 1, failed 0");
  assert.deepEqual(got.splice(0), [hex(1)]);
  assert.equal(await (await run(db, send)).text(), "nothing due");
  assert.equal((await one("select juango_announce_due() d")).d, false);
  await pg.query("update juango_announcements set audience = 'all'");
  assert.equal(await (await run(db, send)).text(), "sent 3, failed 0");
  assert.deepEqual(got.splice(0).sort(), [hex(1), hex(2), gid(3)].sort());
  await pg.query("update juango_announcements set audience = 'dev'");   // 改回去不會再推
  assert.equal(await (await run(db, send)).text(), "nothing due");
  assert.deepEqual(await one("select 對象, 狀態, 成功, 失敗 from 管理.推播公告"), { 對象: "開發帳號", 狀態: "等待送出", 成功: 3, 失敗: 0 });
});

test("平台、預約時間；移除 App 的手機會刪掉", { skip }, async () => {
  const { pg, db, register, one } = await setup();
  await register(hex(1), "ios"); await register(gid(2), "android");
  await pg.query("insert into juango_announcements (title, body, audience, platform, publish_at) values ('a', 'b', 'all', 'ios', now() + interval '1 hour')");
  const send: Senders = { ios: async () => "dead", android: async () => { throw new Error("不該送 Android"); } };
  assert.equal(await (await run(db, send)).text(), "nothing due");
  await pg.query("update juango_announcements set publish_at = now()");
  assert.equal(await (await run(db, send)).text(), "sent 0, failed 0");
  assert.deepEqual((await pg.query("select platform from juango_push_tokens")).rows, [{ platform: "android" }]);
  assert.equal((await one("select sent_audience s from juango_announcements")).s, "all");
});

test("金鑰錯誤：記下原因、不算送出；修好後從上次的地方接著送，不重複", { skip }, async () => {
  const { pg, db, register, one } = await setup();
  for (let i = 1; i <= 450; i++) await register(hex(i), "ios");
  await pg.query("insert into juango_announcements (title, body, audience) values ('a', 'b', 'all')");
  const got: string[] = [];
  let broken = true;
  const send: Senders = { ios: async (p) => { if (broken && p.token > hex(200)) throw new SetupError("金鑰不正確"); got.push(p.token); return "sent"; } };
  assert.equal((await run(db, send)).status, 500);
  assert.deepEqual(await one("select sent, error, sent_audience from juango_announcements"), { sent: 200, error: "金鑰不正確", sent_audience: null });
  assert.equal(await (await run(db, send)).text(), "nothing due");   // 3 分鐘內不重試
  await pg.query("update juango_announcements set claimed_at = now() - interval '4 minutes'");
  broken = false;
  assert.equal(await (await run(db, send)).text(), "sent 250, failed 0");
  assert.equal(new Set(got).size, 450); assert.equal(got.length, 450);
  assert.deepEqual(await one("select sent, error, sent_audience from juango_announcements"), { sent: 450, error: null, sent_audience: "all" });
});

test("登記：格式不對被擋；登出再登記會清掉帳號；關掉就刪除；App 讀不到名單也不能發公告", { skip }, async () => {
  const { pg, register, one } = await setup();
  await assert.rejects(register("not-hex", "ios")); await assert.rejects(register("short", "android"));
  await register(hex(1), "ios", USER);
  assert.equal((await one("select user_id u from juango_push_tokens")).u, USER);
  await register(hex(1), "ios");
  assert.deepEqual(await one("select count(*)::int n, max(user_id::text) u from juango_push_tokens"), { n: 1, u: null });
  await pg.query("select juango_push_unregister($1)", [hex(1)]);
  assert.equal((await one("select count(*)::int n from juango_push_tokens")).n, 0);
  for (const role of ["anon", "authenticated"]) {
    await pg.exec(`set role ${role}`);
    await assert.rejects(pg.query("select * from juango_push_tokens"));
    await assert.rejects(pg.query("insert into juango_announcements (title, body, audience) values ('x', 'y', 'all')"));
    await assert.rejects(pg.query("select * from juango_announce_take()"));
    await pg.exec("reset role");
  }
});

test("送太久先收工，下一次馬上接著送完；刪帳號會一起刪掉登記", { skip }, async () => {
  const { pg, db, register, one } = await setup();
  for (let i = 1; i <= 250; i++) await register(hex(i), "ios", USER);
  await pg.query("insert into juango_announcements (title, body, audience) values ('a', 'b', 'all')");
  let t = 0;
  const got: string[] = [];
  const send: Senders = { ios: async (p) => { got.push(p.token); t += 1000; return "sent"; } };
  assert.equal((await run(db, send, () => t)).status, 202);
  assert.equal(await (await run(db, send, () => t)).text(), "sent 50, failed 0");
  assert.equal(new Set(got).size, 250); assert.equal(got.length, 250);
  await pg.query("delete from auth.users where id = $1", [USER]);
  assert.equal((await one("select count(*)::int n from juango_push_tokens")).n, 0);
});

/** 58 要用到的 Pro 和玩家資料：到期日用真的 12_訂閱.sql 算 */
async function pro(pg: any) {
  const read = (f: string) => readFileSync(new URL(`../../${f}`, import.meta.url), "utf8");
  await pg.exec(`create table juango_battle_players (user_id uuid primary key, name text not null, pid text);
    create table entitlements (user_id uuid, entitlement text, source text, status text, expires_at timestamptz);`);
  await pg.exec(read("12_訂閱.sql"));
  for (let i = 0; i < 2; i++) await pg.exec(read("58_後台公告.sql"));
}

test("帶入每個人的資料：沒有資料、會自動續訂的不送；自己沒有的用範例", { skip }, async () => {
  const { pg, db, register, one } = await setup();
  await pro(pg);
  const uid = (n: number) => `00000000-0000-0000-0000-0000000001${String(n).padStart(2, "0")}`;
  const sub = (n: number, o: { kind?: string; platform?: string; status?: string; ends?: string; days?: number }) => pg.query(
    `insert into user_subscriptions (user_id, product_id, platform, kind, original_transaction_id, expires_at, days, status) values ($1, 'juango_pro_monthly', $2, $3, $4, $5, $6, $7)`,
    [uid(n), o.platform ?? "app_store", o.kind ?? "renewing", `t${n}-${o.kind}`, o.ends ?? null, o.days ?? null, o.status ?? "active"]);
  const END = "2090-01-31T16:30:00Z", SOON = new Date(Date.now() + 2.5 * 86_400_000).toISOString();   // 台灣已經是 2 月 1 日
  for (let n = 1; n <= 8; n++) {
    await pg.query("insert into auth.users values ($1)", [uid(n)]);
    await pg.query("insert into juango_battle_players values ($1, $2, $3)", [uid(n), n === 2 ? "［Pro到期日］$&" : `玩家${n}`, `ab${n}`]);
    await register(hex(n), "ios", uid(n), "1.1.0 (14)");
  }
  await register(hex(9), "ios"); await register(hex(10), "ios", DEV);
  await sub(1, { ends: END });                                   // 自動續訂
  await sub(2, { ends: END, status: "canceled" });               // 取消了，還沒到期
  await sub(3, { kind: "prepaid", days: 180 });                  // 衝刺包
  await pg.query("insert into entitlements values ($1, 'juango_pro', 'promo', 'active', $2)", [uid(4), END]);
  await sub(5, { ends: "2020-01-01T00:00:00Z", status: "expired" });
  await sub(6, { ends: END, status: "grace" });
  await sub(7, { ends: SOON, platform: "promo" });               // 送的不會續訂

  const got: Record<string, string> = {}, calls: string[] = [];
  const spy = { rpc: (f: string, a: any) => { calls.push(f); return db.rpc(f, a); } } as Db;
  const send: Senders = { ios: async (p, n) => { got[Number.parseInt(p.token, 16)] = `${n.title}|${n.body}`; return "sent"; } };
  const create = async (t: string, b: string) => (await one(`select admin_announce_create('${t}', '${b}') id`)).id;
  for (const bad of ["［Pro到期］", "［］", "［重要］"]) assert.equal(await create("a", bad), null);
  assert.equal((await one("select count(*)::int n from juango_announcements")).n, 0);

  const id = Number(await create("［名稱］你好", "您的 Pro 將於［Pro到期日］結束，［Pro到期日］"));
  assert.equal(await (await run(spy, send)).text(), "sent 1, failed 0");
  assert.match(got[10], /^小捲你好\|您的 Pro 將於20\d\d 年 \d+ 月 \d+ 日結束，20\d\d 年 \d+ 月 \d+ 日$/);
  delete got[10];
  assert.equal((await one(`select admin_announce_release(${id}) r`)).r, "ok", "自己沒有 Pro 也發得出去");
  assert.equal(await (await run(spy, send)).text(), "sent 4, failed 0, skipped 6");
  assert.deepEqual(Object.keys(got), ["2", "3", "4", "7"]);
  const day = "2090 年 2 月 1 日";
  assert.equal(got[2], `［Pro到期日］$&你好|您的 Pro 將於${day}結束，${day}`, "名稱裡的符號照原樣");
  const have = (await one("select admin_announce_list() l")).l.have.filter((h: any) => h.fields.includes("Pro到期日"));
  assert.equal(have.reduce((n: number, h: any) => n + h.phones, 0), 4, "後台顯示的支數和實際送出的一樣");

  await create("a", "剩［Pro剩餘天數］天，代碼［好友代碼］"); await pg.query("update juango_announcements set audience = 'all' where sent_audience is null");
  await run(spy, send);
  assert.equal(got[7], "a|剩3 天，代碼AB7".replace("3 天", "3天"));

  // 不經後台建立的錯字：整則停下來，不會把 ［］ 送出去
  for (const k in got) delete got[k];
  await pg.query("insert into juango_announcements (title, body, audience) values ('a', '［亂打］', 'all')");
  assert.equal((await run(spy, send)).status, 500);
  assert.deepEqual(got, {});
  assert.match((await one("select error e from juango_announcements order by id desc limit 1")).e, /亂打/);

  calls.length = 0;
  await create("一般", "公告"); await run(spy, send);
  assert.equal(got[10], "一般|公告"); assert.ok(!calls.includes("juango_announce_values"));
  for (const role of ["anon", "authenticated"]) {
    await pg.exec(`set role ${role}`);
    await assert.rejects(pg.query("select * from juango_announce_values('{1}')"), /permission denied/);
    await pg.exec("reset role");
  }
});

test("後台發公告：先發給自己、收到了才能發給所有人；預約、取消、重按都不會多送", { skip }, async () => {
  const { pg, db, register, one } = await setup();
  await pro(pg);
  // 後台的函式回傳單一值，和送出用的「一列一列」不同
  const kinds: string[] = [];
  const adminDb = { async rpc(fn: string, a: Record<string, unknown> = {}) {
    if (fn === "beta_rate_hit") { kinds.push(String(a.p_kind)); return { data: true, error: null }; }
    const names = Object.keys(a);
    try {
      const r = await pg.query(`select ${fn}(${names.map((n, i) => `${n} => $${i + 1}`).join(", ")}) v`, Object.values(a));
      const v = r.rows[0].v;
      return { data: typeof v === "bigint" ? Number(v) : v, error: null };
    } catch (e) { return { data: null, error: { message: String(e) } }; }
  } } as unknown as Db;
  const KEY = "a-long-enough-admin-key";
  const act = async (body: object, key = KEY) => (await admin(new Request("https://x/", { method: "POST", headers: { "x-admin-key": key, "content-type": "application/json" }, body: JSON.stringify(body) }),
    adminDb, (k) => k === "BETA_ADMIN_KEY" ? KEY : undefined, null)).json();
  const list = async () => { const r = await act({ action: "announces" }); return { state: r.items[0]?.state, sent: r.items[0]?.sent, reach: r.reach, n: r.items.length }; };
  const got: string[] = [];
  const send: Senders = { ios: async (p) => { got.push(p.token); return "sent"; }, android: async (p) => { got.push(p.token); return "sent"; } };

  assert.equal((await act({ action: "announce", title: "a", body: "b" }, "wrong")).error, "unauthorized");
  for (const bad of [{ title: " ", body: "b" }, { title: "字".repeat(61), body: "b" }, { title: "a", body: "" }, { title: "a", body: "b", url: "http://x.y" }, { title: "a", body: "b", url: "https://" }, { title: "a", body: "b", platform: "web" }]) {
    assert.equal((await act({ action: "announce", ...bad })).error, "invalid");
  }
  assert.equal((await list()).n, 0);

  // 前端硬塞 audience 也只會發給開發帳號；這時還沒有開發帳號的手機
  await register(hex(2), "ios", USER); await register(gid(3), "android");
  const { id } = await act({ action: "announce", title: "🎉".repeat(60), body: "內容", url: "https://howweichi.me/", audience: "all" });
  assert.equal((await list()).state, "waiting");
  assert.equal((await act({ action: "announce_all", id })).error, "invalid");   // 還沒送
  await run(db, send);
  assert.deepEqual(got, []);
  assert.match((await act({ action: "announce_all", id })).message, /還沒有任何開發帳號/);

  await register(hex(1), "ios", DEV);
  assert.equal((await act({ action: "announce_again", id })).ok, true);
  assert.equal((await act({ action: "announce_again", id })).error, "invalid");   // 等待送出時不重複排
  await run(db, send);
  assert.deepEqual(got.splice(0), [hex(1)]);
  assert.deepEqual(await list(), { state: "previewed", sent: 1, n: 1, reach: { dev: { ios: 1, android: 0 }, all: { ios: 2, android: 1 } } });

  // 預約 → 取消 → 再預約，時間到才送
  for (const at of ["2020-01-01T00:00:00Z", "x", 5, new Date(Date.now() + 800 * 86_400_000).toISOString()]) assert.equal((await act({ action: "announce_all", id, at })).error, "invalid");
  const at = new Date(Date.now() + 3_600_000).toISOString();
  assert.equal((await act({ action: "announce_all", id, at })).ok, true);
  assert.equal((await list()).state, "scheduled");
  assert.equal((await act({ action: "announce_all", id })).error, "invalid");
  assert.equal(await (await run(db, send)).text(), "nothing due");
  assert.equal((await act({ action: "announce_cancel", id })).ok, true);
  assert.equal(await (await run(db, send)).text(), "nothing due");
  assert.equal((await list()).state, "previewed");
  assert.equal((await act({ action: "announce_cancel", id })).error, "invalid");

  assert.equal((await act({ action: "announce_all", id })).ok, true);
  assert.equal((await act({ action: "announce_all", id })).error, "invalid");   // 重按
  assert.equal(await (await run(db, send)).text(), "sent 3, failed 0");
  assert.equal((await list()).state, "sent");
  for (const action of ["announce_all", "announce_again", "announce_cancel"]) assert.equal((await act({ action, id })).error, "invalid");
  assert.equal(await (await run(db, send)).text(), "nothing due");
  assert.equal(got.length, 3);
  assert.equal((await act({ action: "announce_all", id: 999 })).error, "invalid");
  assert.equal((await act({ action: "announce_all", id: "1" })).error, "not_found");
  assert.deepEqual([...new Set(kinds)], ["admin-review"]);
  for (const role of ["anon", "authenticated"]) {
    await pg.exec(`set role ${role}`);
    await assert.rejects(pg.query("select admin_announce_create('a', 'b')"), /permission denied/);
    await assert.rejects(pg.query("select admin_announce_release(1)"), /permission denied/);
    await assert.rejects(pg.query("select admin_announce_list()"), /permission denied/);
    await pg.exec("reset role");
  }
  assert.equal((await one("select count(*)::int n from juango_announcements")).n, 1);

  // 只發給某些版本：試發不管版本；沒回報或亂填版本的算「?」
  await register(hex(1), "ios", DEV, "1.1.0 (13)"); await register(hex(4), "ios", "", "1.1.0 (14)"); await register(gid(5), "android", "", "1.1.0 (9)"); await register(gid(7), "android", "", "1.1.0 (10)"); await register(hex(6), "ios", "", "亂寫");
  for (const v of ["999999999999 (1)", "1..2 (3)", ". (1)", "1.1.0 (99999999999)"]) await register(hex(6), "ios", "", v);   // 沒登入也能登記，亂填不能弄壞列表
  assert.deepEqual((await act({ action: "announces" })).versions.map((v: any) => [v.key, Number(v.phones)]),
    [["ios 1.1.0 (14)", 1], ["ios 1.1.0 (13)", 1], ["ios ?", 2], ["android 1.1.0 (10)", 1], ["android 1.1.0 (9)", 1], ["android ?", 1]]);
  got.length = 0;
  const two = (await act({ action: "announce", title: "新版", body: "b" })).id;
  await run(db, send);
  assert.deepEqual(got.splice(0), [hex(1)]);
  for (const versions of [[], "ios ?", ["ios"], [1]]) assert.equal((await act({ action: "announce_all", id: two, versions })).error, "invalid");
  assert.equal((await act({ action: "announce_all", id: two, versions: ["ios 1.1.0 (14)", "android 1.1.0 (9)"] })).ok, true);
  assert.equal(await (await run(db, send)).text(), "sent 2, failed 0");
  assert.deepEqual(got.sort(), [hex(4), gid(5)].sort());
});
