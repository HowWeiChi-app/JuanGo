// 通知開發者自己（65_後台推播.sql、functions/_shared/tell.ts）。SQL 用 PGlite 跑，設定方法見 store-sql.test.ts。
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { tell } from "../_shared/tell.ts";
import { handle } from "../admin-data/handler.ts";
import type { Db } from "../_shared/db.ts";

const T1 = "a1".repeat(32), T2 = "b2".repeat(32);
const letter = { subject: "信", text: "a@x 的內容", html: "<p>a@x</p>" };
const push = { title: "3 件新的回報", body: "問題回報 3 件", open: "reports" as const };

async function world(o: { phones?: { token: string; device: string; sandbox: boolean }[]; reply?: (url: string) => [number, unknown?]; apns?: boolean; dbDown?: boolean; mailDown?: boolean } = {}) {
  const k = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
  const pem = `-----BEGIN PRIVATE KEY-----\n${Buffer.from(await crypto.subtle.exportKey("pkcs8", k.privateKey)).toString("base64")}\n-----END PRIVATE KEY-----`;
  const calls: { url: string; headers: Record<string, string>; body: any }[] = [], mails: any[] = [], dropped: string[] = [];
  const db = { async rpc(fn: string, a: any) {
    if (fn === "admin_phones") return o.dbDown ? { data: null, error: { message: "down" } } : { data: o.phones ?? [{ token: T1, device: "DEV1", sandbox: true }], error: null };
    if (fn === "admin_phone_drop") dropped.push(a.p_token);
    return { data: null, error: null };
  } } as unknown as Db;
  const env = (n: string) => ({ ADMIN_DEVICE_KEYS: "DEV1:FACE1, DEV2:FACE2", ...(o.apns === false ? {} : { APNS_KEY: pem, APNS_KEY_ID: "K", APNS_TEAM_ID: "T" }) } as Record<string, string>)[n];
  const http = (async (url: string, init: any) => {
    calls.push({ url, headers: init.headers, body: JSON.parse(init.body) });
    const [status, body] = (o.reply ?? (() => [200]))(url);
    return new Response(body === undefined ? null : JSON.stringify(body), { status });
  }) as unknown as typeof fetch;
  const mail = async (m: any) => { if (o.mailDown) throw new Error("smtp"); mails.push(m); };
  return { calls, mails, dropped, post: { db, env, http, mail, to: "me@x" } };
}

test("送到手機就不寄信；內容帶要打開哪一頁，送到後台 App", async () => {
  const w = await world();
  await tell(w.post, push, letter);
  assert.equal(w.mails.length, 0);
  assert.equal(w.calls.length, 1);
  assert.ok(w.calls[0].url.startsWith("https://api.sandbox.push.apple.com/") && w.calls[0].url.endsWith(T1));
  assert.equal(w.calls[0].headers["apns-topic"], "me.howweichi.hwcadmin");
  assert.equal(w.calls[0].headers["apns-collapse-id"], undefined);   // 兩個新申請是兩則，不能蓋掉
  assert.deepEqual(w.calls[0].body, { aps: { alert: { title: push.title, body: push.body }, sound: "default", "thread-id": "reports" }, open: "reports" });
});

test("一支都沒送到就寄信；兩種都要的一定寄；都不行要講", async () => {
  const quiet = console.error; console.error = () => {};
  try {
    for (const o of [{ phones: [] }, { apns: false }, { dbDown: true }, { reply: () => [500] as [number] }, { reply: () => [403, { reason: "InvalidProviderToken" }] as [number, unknown] }]) {
      const w = await world(o);
      await tell(w.post, push, letter);
      assert.deepEqual(w.mails, [{ to: "me@x", ...letter }], JSON.stringify(o));
    }
    const both = await world();
    await tell(both.post, push, letter, true);
    assert.deepEqual([both.calls.length, both.mails.length], [1, 1]);
    await assert.rejects(tell((await world({ phones: [], mailDown: true })).post, push, letter), /smtp/);
    await assert.rejects(tell({ ...(await world({ phones: [] })).post, mail: null }, push, letter), /沒設定/);
  } finally { console.error = quiet; }
});

test("Apple 一直沒回應：等一下就放棄，信照寄；兩種都要的不用等", async () => {
  const quiet = console.error; console.error = () => {};
  try {
    const stuck = ((_: string, init: RequestInit) => new Promise((_ok, no) => init.signal!.addEventListener("abort", () => no(new Error("timeout"))))) as unknown as typeof fetch;
    const alive = setTimeout(() => {}, 5000);   // AbortSignal 的計時器不會撐住 node
    const w = await world();
    await tell({ ...w.post, http: stuck, wait: 50 }, push, letter);
    assert.equal(w.mails.length, 1);
    const both = await world(), t = tell({ ...both.post, http: stuck, wait: 300 }, push, letter, true);
    await new Promise((r) => setTimeout(r, 50));
    assert.equal(both.mails.length, 1);          // 推播還卡著，信已經寄了
    await t; clearTimeout(alive);
  } finally { console.error = quiet; }
});

test("解除綁定的裝置不送；App 刪掉的手機移除，另一支照送", async () => {
  const w = await world({ phones: [{ token: T1, device: "OLD", sandbox: false }] });
  await tell(w.post, push, letter);
  assert.deepEqual([w.calls.length, w.mails.length], [0, 1]);
  const two = await world({ phones: [{ token: T1, device: "DEV1", sandbox: false }, { token: T2, device: "DEV2", sandbox: false }], reply: (u) => u.endsWith(T1) ? [410, { reason: "Unregistered" }] : [200] });
  await tell(two.post, push, letter);
  assert.deepEqual([two.dropped, two.mails.length], [[T1], 0]);
});

test("登記手機：裝置金鑰就好，記的是簽名的那台；沒綁定的不行", async () => {
  const pair = () => crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
  const pub = async (k: CryptoKeyPair) => Buffer.from(await crypto.subtle.exportKey("raw", k.publicKey)).toString("base64");
  const other = await pair(), dev = await pair(), face = await pair(), key = "k".repeat(20);
  const keys = `${await pub(other)}:${await pub(other)},${await pub(dev)}:${await pub(face)}`;
  const saved: any[] = [];
  const db = { async rpc(fn: string, a: any) { if (fn === "beta_rate_hit") return { data: true, error: null }; saved.push([fn, a]); return { data: null, error: null }; } } as unknown as Db;
  const go = async (b: any, by = dev) => {
    const raw = JSON.stringify(b), ts = String(Math.floor(Date.now() / 1000));
    const sig = Buffer.from(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, by.privateKey, new TextEncoder().encode(`admin-data\n${ts}\n${raw}`))).toString("base64");
    const r = await handle(new Request("https://x/", { method: "POST", headers: { "x-admin-key": key, "x-admin-ts": ts, "x-admin-sig": sig, "content-type": "application/json" }, body: raw }), db, (k) => k === "BETA_ADMIN_KEY" ? key : k === "ADMIN_DEVICE_KEYS" ? keys : undefined);
    return await r.json() as any;
  };
  assert.equal((await go({ action: "push", token: T1, sandbox: true, device: "假的" })).ok, true);
  assert.equal((await go({ action: "push", token: null })).ok, true);
  assert.deepEqual(saved, [["admin_phone_save", { p_device: await pub(dev), p_token: T1, p_sandbox: true }], ["admin_phone_save", { p_device: await pub(dev), p_token: null, p_sandbox: false }]]);
  assert.equal((await go({ action: "push", token: T1 }, await pair())).error, "device");
  for (const token of ["", "xyz", 5, undefined]) assert.equal((await go({ action: "push", token })).error, "invalid");
  assert.equal(saved.length, 2);
});

test("SQL：一台裝置一支、代碼換了就換掉、可以重跑、使用者碰不到", { skip: process.env.PGLITE ? false : "沒設 PGLITE" }, async () => {
  const { PGlite } = await import(pathToFileURL(process.env.PGLITE!).href);
  const pg = new PGlite(), sql = readFileSync(new URL("../../65_後台推播.sql", import.meta.url), "utf8");
  await pg.exec("create role anon; create role authenticated; create role service_role");
  await pg.exec(sql); await pg.exec(sql);
  const save = (d: string, t: string | null) => pg.query("select admin_phone_save($1, $2, true)", [d, t]);
  const list = async () => ((await pg.query("select admin_phones() x")).rows[0] as any).x.map((p: any) => [p.device, p.token]);
  await save("D1", "t1"); await save("D1", "t2"); await save("D2", "t3");
  assert.deepEqual((await list()).sort(), [["D1", "t2"], ["D2", "t3"]]);
  await save("D3", "t3");                     // 同一支手機重新產生綁定碼
  assert.deepEqual((await list()).sort(), [["D1", "t2"], ["D3", "t3"]]);
  await save("D1", null); await pg.query("select admin_phone_drop('t3')");
  assert.deepEqual(await list(), []);
  const open = (await pg.query("select proname from pg_proc where proname like 'admin_phone%' and (has_function_privilege('anon', oid, 'execute') or has_function_privilege('authenticated', oid, 'execute'))")).rows;
  assert.deepEqual(open, []);
  assert.equal(((await pg.query("select has_table_privilege('authenticated', 'juango_admin_phones', 'select') x")).rows[0] as any).x, false);
});
