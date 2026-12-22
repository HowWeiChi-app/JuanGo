// 用 node 測推播公告：node --test supabase/functions/test/
// SQL 用 PGlite 跑（設定方法見 store-sql.test.ts），沒設 PGLITE 就略過那幾項。
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { run } from "../push-announce/handler.ts";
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
  const register = async (token: string, platform: string, uid = "") => {
    await pg.query("select set_config('test.uid', $1, false)", [uid]);
    await pg.query("select juango_push_register($1, $2, 'me.howweichi.juango')", [token, platform]);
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
