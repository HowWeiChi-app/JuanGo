// 商店事件 → handler → 真的 SQL（12、29、02）→ my_account()。用 PGlite（WASM 版 Postgres），不用裝資料庫：
//   PGLITE=<放 @electric-sql/pglite 的資料夾>/node_modules/@electric-sql/pglite/dist/index.js node --test supabase/functions/test/
// 沒設 PGLITE 就略過。Supabase 的 auth、角色和其他檔案的表在這裡用最小的假定義。
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { handle } from "../revenuecat-webhook/handler.ts";
import type { Db } from "../_shared/db.ts";
import { DAY, event, NOW, U1, U2 } from "./store-events.ts";

const path = process.env.PGLITE;
const skip = path ? false : "沒設 PGLITE";
const AUTH = "Bearer test-webhook-secret-123456";
const sql = (f: string) => readFileSync(new URL(`../../${f}`, import.meta.url), "utf8");

const STUBS = `
create role anon; create role authenticated; create role service_role;
create schema auth;
create table auth.users (id uuid primary key);
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
create table public.entitlements (user_id uuid, entitlement text, status text, expires_at timestamptz);
create table public.juango_battle_players (user_id uuid, pid text, placed_level int);
create function public.battle_player(p text) returns public.juango_battle_players language sql as $$ select auth.uid(), 'abc', 1 $$;
create table public.juango_dev_testers (user_id uuid);
`;

async function setup() {
  const { PGlite } = await import(pathToFileURL(path!).href);
  const pg = new PGlite();
  await pg.exec(STUBS);
  for (const f of ["12_訂閱.sql", "29_商店訂閱.sql", "30_認領匿名購買.sql", "02_帳號資訊.sql"]) await pg.exec(sql(f));
  await pg.exec(sql("29_商店訂閱.sql")); // 可重跑
  await pg.query("insert into auth.users values ($1), ($2)", [U1, U2]);
  const db = {
    async rpc(_fn: string, a: { p: unknown }) {
      try {
        const r = await pg.query("select juango_store_apply($1::jsonb) as x", [JSON.stringify(a.p)]);
        return { data: r.rows[0].x, error: null };
      } catch (e) { return { data: null, error: { message: String(e) } }; }
    },
  } as unknown as Db;
  const send = async (ev: unknown): Promise<string> => {
    const req = new Request("http://x/", { method: "POST", headers: { authorization: AUTH }, body: JSON.stringify({ event: ev }) });
    return (await (await handle(req, db, () => AUTH)).json()).result;
  };
  const rows = async () => (await pg.query("select user_id, product_id, kind, platform, status, original_transaction_id txn, expires_at, days from user_subscriptions order by id")).rows as Record<string, any>[];
  const account = async (u = U1) => {
    await pg.query("select set_config('test.uid', $1, false)", [u]);
    const a = (await pg.query("select my_account() a, my_subscription() s")).rows[0] as any;
    return { plan: a.a.plan, supporter: a.s.supporter, renewing: a.s.renewing, end: a.a.expires_at ? Date.parse(a.a.expires_at) : null };
  };
  return { pg, send, rows, account };
}
const near = (a: number | null, b: number) => assert.ok(a !== null && Math.abs(a - b) < 1000, `${a} != ${b}`);

test("購買寫一列；重送同一事件不重複；續訂更新同一列", { skip }, async () => {
  const { send, rows, account } = await setup();
  const buy = event("INITIAL_PURCHASE");
  assert.equal(await send(buy), "applied");
  assert.equal(await send(buy), "duplicate");
  assert.equal((await rows()).length, 1);
  assert.deepEqual([(await rows())[0].product_id, (await rows())[0].platform, (await rows())[0].status], ["juango.pro_monthly", "app_store", "active"]);
  assert.equal((await account()).plan, "juango");
  await send(event("RENEWAL", { transaction_id: "t2", expiration_at_ms: NOW + 60 * DAY }));
  assert.equal((await rows()).length, 1);
  near((await account()).end, NOW + 60 * DAY);
});

test("GOs（Google Play、含 base plan）解鎖 gos；SQL 的 like 條件符合新商品 ID", { skip }, async () => {
  const { send, account, pg } = await setup();
  await send(event("INITIAL_PURCHASE", { product_id: "gos.pro_yearly:yearly", store: "PLAY_STORE" }));
  assert.equal((await account()).plan, "gos");
  const r = await pg.query("select has_pro($1) j, has_pro($1, 'gos_pro') g", [U1]);
  assert.deepEqual(r.rows[0], { j: true, g: true });
});

test("取消：用到到期日；晚到的舊事件不蓋掉；過期後沒有 Pro", { skip }, async () => {
  const { send, rows, account } = await setup();
  const buy = event("INITIAL_PURCHASE");
  const cancel = event("CANCELLATION", { cancel_reason: "UNSUBSCRIBE" });
  assert.equal(await send(cancel), "applied"); // 順序顛倒
  assert.equal(await send(buy), "stale");
  assert.equal((await rows())[0].status, "canceled");
  assert.deepEqual([(await account()).plan, (await account()).renewing], ["juango", false]);
  await send(event("EXPIRATION", { expiration_at_ms: NOW - 1000 }));
  assert.equal((await account()).plan, null);
});

test("扣款失敗：寬限期內保留，之後的 BILLING_ERROR 取消不縮短", { skip }, async () => {
  const { send, account } = await setup();
  await send(event("INITIAL_PURCHASE", { expiration_at_ms: NOW - 1000 }));
  await send(event("BILLING_ISSUE", { expiration_at_ms: NOW - 1000, grace_period_expiration_at_ms: NOW + 6 * DAY }));
  assert.equal(await send(event("CANCELLATION", { cancel_reason: "BILLING_ERROR", expiration_at_ms: NOW - 1000 })), "ignored");
  near((await account()).end, NOW + 6 * DAY);
});

test("退款：馬上沒有；之後的到期事件仍記退款；撤銷退款恢復", { skip }, async () => {
  const { send, rows, account } = await setup();
  await send(event("INITIAL_PURCHASE"));
  await send(event("CANCELLATION", { cancel_reason: "CUSTOMER_SUPPORT", price: -1.99 }));
  assert.equal((await account()).plan, null);
  await send(event("EXPIRATION"));
  assert.equal((await rows())[0].status, "refunded");
  await send(event("REFUND_REVERSED"));
  assert.equal((await account()).plan, "juango");
});

const pass = (txn: string, o: Record<string, unknown> = {}) =>
  event("NON_RENEWING_PURCHASE", { product_id: "juango.pass_180", transaction_id: txn, original_transaction_id: txn, expiration_at_ms: null, ...o });

test("180 天衝刺包：兩次疊加 360 天；重送不多加；退一次扣回", { skip }, async () => {
  const { send, rows, account } = await setup();
  const first = pass("p1");
  await send(first);
  await send(pass("p2"));
  assert.equal(await send(first), "duplicate");
  assert.equal(await send({ ...first, id: "evt-other-id" }), "applied"); // 同一筆交易、不同事件 id：還是一列
  assert.equal((await rows()).length, 2);
  near((await account()).end, NOW + 360 * DAY);
  await send(pass("p2", { type: "CANCELLATION", cancel_reason: "CUSTOMER_SUPPORT", purchased_at_ms: NOW + DAY }));
  near((await account()).end, NOW + 180 * DAY);
});

test("衝刺包接在訂閱後面；訂閱標成過期後天數不縮短", { skip }, async () => {
  const { send, account } = await setup();
  const subEnd = NOW + 20;
  await send(event("INITIAL_PURCHASE", { expiration_at_ms: NOW + 30 * DAY }));
  await send(pass("p1"));
  near((await account()).end, NOW + 210 * DAY);
  await send(event("EXPIRATION", { expiration_at_ms: subEnd, event_timestamp_ms: NOW + 100 }));
  near((await account()).end, subEnd + 180 * DAY);
});

test("贊助不解鎖，只有贊助者徽章；退款收回", { skip }, async () => {
  const { send, rows, account } = await setup();
  const tip = { product_id: "juango.tip.mars", expiration_at_ms: null };
  await send(event("NON_RENEWING_PURCHASE", { ...tip, transaction_id: "tip1" }));
  await send(event("NON_RENEWING_PURCHASE", { ...tip, transaction_id: "tip2" }));
  assert.equal((await rows()).length, 2);
  assert.deepEqual([(await account()).plan, (await account()).supporter], [null, true]);
  for (const t of ["tip1", "tip2"]) await send(event("CANCELLATION", { ...tip, transaction_id: t, cancel_reason: "CUSTOMER_SUPPORT" }));
  assert.equal((await account()).supporter, false);
});

test("轉移帳號搬走商店紀錄、promo 不動；找不到帳號的可以重送", { skip }, async () => {
  const { send, account, pg } = await setup();
  await pg.query("insert into user_subscriptions (user_id, product_id, platform, kind, original_transaction_id, expires_at) values ($1, 'juango.pro_yearly', 'promo', 'renewing', 'review', now() + interval '1 day')", [U1]);
  await send(event("INITIAL_PURCHASE", { product_id: "gos.pro_monthly" }));
  await send({ id: "move", type: "TRANSFER", event_timestamp_ms: NOW, transferred_from: [U1], transferred_to: [U2] });
  assert.equal((await account(U1)).plan, "juango");
  assert.equal((await account(U2)).plan, "gos");

  const late = "33333333-3333-4333-8333-333333333333";
  const ev = pass("p9", { app_user_id: late, original_app_user_id: late, aliases: [] });
  assert.equal(await send(ev), "no_user");
  await pg.query("insert into auth.users values ($1)", [late]);
  assert.equal(await send(ev), "applied");
});

test("App 的角色不能呼叫寫入函式", { skip }, async () => {
  const { pg } = await setup();
  const r = await pg.query("select has_function_privilege('authenticated', 'juango_store_apply(jsonb)', 'execute') a, has_function_privilege('anon', 'juango_store_apply(jsonb)', 'execute') b, has_function_privilege('service_role', 'juango_store_apply(jsonb)', 'execute') c");
  assert.deepEqual(r.rows[0], { a: false, b: false, c: true });
});

test("沒登入的購買：登入後用匿名 ID 認領一次", { skip }, async () => {
  const { pg, send, rows, account } = await setup();
  const anon = "$RCAnonymousID:0123456789abcdef0123456789abcdef";
  assert.equal(await send(event("INITIAL_PURCHASE", { app_user_id: anon, original_app_user_id: anon, aliases: [anon] })), "no_user");
  assert.equal((await rows()).length, 0);
  const claim = async (id: string, u: string) => {
    await pg.query("select set_config('test.uid', $1, false)", [u]);
    return (await pg.query("select juango_store_claim($1) as n", [id]) as any).rows[0].n;
  };
  assert.equal(await claim(anon, ""), 0);
  assert.equal(await claim("$RCAnonymousID:ffffffffffffffffffffffffffffffff", U1), 0);
  assert.equal(await claim(anon, U1), 1);
  assert.equal(await claim(anon, U2), 0);
  assert.deepEqual((await rows()).map((r) => r.user_id), [U1]);
  assert.ok((await account(U1)).plan);
});

test("記下是不是測試購買、金額和兌換碼；退款不清掉；舊紀錄用交易編號補", { skip }, async () => {
  const { pg, send } = await setup();
  const how = async (txn: string) => (await pg.query("select sandbox, price::float price, offer_code from user_subscriptions where original_transaction_id = $1", [txn])).rows[0];
  await send(pass("a", { environment: "SANDBOX", price: 9.99 }));
  assert.deepEqual(await how("a"), { sandbox: true, price: 9.99, offer_code: null });
  await send(pass("b", { price: 0, offer_code: "XMAS" }));
  assert.deepEqual(await how("b"), { sandbox: false, price: 0, offer_code: "XMAS" });
  await send(pass("b", { type: "CANCELLATION", cancel_reason: "CUSTOMER_SUPPORT", price: -9.99, environment: undefined }));
  assert.deepEqual(await how("b"), { sandbox: false, price: 0, offer_code: "XMAS" });
  await pg.query("insert into user_subscriptions (user_id, product_id, platform, kind, original_transaction_id) values ($1, 'x', 'app_store', 'tip', '2000001234567890'), ($1, 'x', 'app_store', 'tip', '460001234567890'), ($1, 'x', 'play_store', 'tip', 'GPA.1')", [U1]);
  await pg.exec(sql("29_商店訂閱.sql"));
  assert.deepEqual([await how("2000001234567890"), await how("460001234567890"), await how("GPA.1")].map((r: any) => r.sandbox), [true, false, null]);
});

const gift = (pg: any, days: number, status = "active") => pg.query(
  "insert into entitlements values ($1, 'juango_pro', $2, to_timestamp($3::float8 / 1000))", [U1, status, NOW + days * DAY]);

test("衝刺包接在送的 Pro 後面；送的到期後不縮短；收回送的就不接", { skip }, async () => {
  const { pg, send, account } = await setup();
  await gift(pg, 31);
  near((await account()).end, NOW + 31 * DAY);
  await send(pass("p1", { price: 0, offer_code: "XMAS" }));
  near((await account()).end, NOW + 211 * DAY);
  await send(pass("p2"));
  near((await account()).end, NOW + 391 * DAY);
  await pg.query("update entitlements set status = 'expired'");
  near((await account()).end, NOW + 360 * DAY);
});

test("買衝刺包時送的已經過期：從購買時間算；買了 100 天後，送的 10 天早就用完也不縮短", { skip }, async () => {
  const a = await setup();
  await gift(a.pg, -5);
  await a.send(pass("p1"));
  near((await a.account()).end, NOW + 180 * DAY);
  const b = await setup();
  await gift(b.pg, -90);
  await b.send(pass("p1", { purchased_at_ms: NOW - 100 * DAY }));
  near((await b.account()).end, NOW + 90 * DAY);
});

test("測試購買每次只給 1 天、不累加，也不影響真的購買", { skip }, async () => {
  const { pg, send, account } = await setup();
  for (let i = 0; i < 5; i++) await send(pass("s" + i, { environment: "SANDBOX", price: 9 }));
  near((await account()).end, NOW + DAY);
  await gift(pg, 31);
  near((await account()).end, NOW + 31 * DAY);
  await send(pass("real"));
  await send(pass("s9", { environment: "SANDBOX", purchased_at_ms: NOW + 1000 }));
  near((await account()).end, NOW + 211 * DAY);
});

test("舊的匿名測試購買（沒記 sandbox）認領後也只給 1 天", { skip }, async () => {
  const { pg, send, rows, account } = await setup();
  const anon = "$RCAnonymousID:0123456789abcdef0123456789abcdef", txn = "2000001234567890";
  await send(pass(txn, { app_user_id: anon, original_app_user_id: anon, aliases: [anon], environment: undefined }));
  await pg.query("select set_config('test.uid', $1, false)", [U1]);
  await pg.query("select juango_store_claim($1)", [anon]);
  assert.equal((await rows()).length, 1);
  near((await account()).end, NOW + DAY);
});

test("單字上限的寬限期從真的到期那天算（24）", { skip }, async () => {
  const { pg, send } = await setup();
  const s24 = sql("24_單字上限提醒.sql"), at = s24.indexOf("create or replace function public.quota_pro_ended(");
  await pg.exec(s24.slice(at, s24.indexOf("$$;", at) + 3));
  await gift(pg, -190);
  await send(pass("p1", { purchased_at_ms: NOW - 200 * DAY }));
  const end = async () => ((await pg.query("select quota_pro_ended($1) x", [U1])) as any).rows[0].x.getTime();
  near(await end(), NOW - 10 * DAY);
});
