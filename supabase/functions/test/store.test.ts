// 用 node 測商店訂閱的事件整理和 handler：node --test supabase/functions/test/
// 資料庫換成假的。寫進哪一列、重送、退款、天數疊加在 store-sql.test.ts（真的跑 SQL）。
import { test } from "node:test";
import assert from "node:assert/strict";
import { handle, product, toChange, type Change } from "../revenuecat-webhook/handler.ts";
import type { Db } from "../_shared/db.ts";
import { event, U1 } from "./store-events.ts";

const AUTH = "Bearer test-webhook-secret-123456";
const env = (extra: Record<string, string> = {}) => (k: string) => ({ REVENUECAT_WEBHOOK_AUTH: AUTH, ...extra } as Record<string, string>)[k];

function setup(result = "applied", error: { message: string } | null = null) {
  const calls: unknown[] = [];
  const db = { async rpc(fn: string, a: unknown) { calls.push([fn, a]); return { data: result, error }; } } as unknown as Db;
  return { db, calls };
}
const post = (ev: unknown, auth = AUTH) =>
  new Request("http://x/", { method: "POST", headers: { authorization: auth }, body: JSON.stringify({ api_version: "1.0", event: ev }) });
const row = (e: Record<string, unknown>) => toChange(e) as Extract<Change, { kind: string }>;

test("商品 ID：四個訂閱、衝刺包、贊助；Google Play 的 base plan 去掉；別的商品不收", () => {
  for (const id of ["juango.pro_monthly", "juango.pro_yearly", "gos.pro_monthly", "gos.pro_yearly:yearly"]) assert.equal(product(id)?.kind, "renewing", id);
  assert.deepEqual(product("juango.pass_180:p6m"), { product_id: "juango.pass_180", kind: "prepaid" });
  assert.equal(product("juango.tip.mars")?.kind, "tip");
  assert.equal(product("lingo.pro_monthly"), null);
  assert.equal(product("juango_pro_monthly"), null);
});

test("訂閱用 original_transaction_id；衝刺包和贊助用這次的 transaction_id", () => {
  const ids = { original_transaction_id: "first", transaction_id: "this" };
  assert.equal(row(event("RENEWAL", ids)).transaction_id, "first");
  assert.equal(row(event("NON_RENEWING_PURCHASE", { ...ids, product_id: "juango.pass_180" })).transaction_id, "this");
  assert.equal(row(event("NON_RENEWING_PURCHASE", { ...ids, product_id: "juango.pass_180" })).days, 180);
  assert.equal(row(event("NON_RENEWING_PURCHASE", { ...ids, product_id: "juango.tip.mars" })).days, null);
});

test("匿名 ID 不算帳號，從 aliases 找 Supabase user id", () => {
  assert.deepEqual(row(event("RENEWAL", { app_user_id: "$RCAnonymousID:abc", original_app_user_id: "$RCAnonymousID:abc", aliases: [U1.toUpperCase()] })).users, [U1]);
});

test("不用寫的事件", () => {
  for (const t of ["TEST", "PRODUCT_CHANGE", "SUBSCRIPTION_PAUSED", "TEMPORARY_ENTITLEMENT_GRANT", "NEW_FUTURE_TYPE"]) assert.equal(toChange(event(t)), "ignored", t);
  assert.equal(toChange(event("CANCELLATION", { cancel_reason: "BILLING_ERROR" })), "ignored");
  assert.equal(toChange(event("INITIAL_PURCHASE", { store: "PROMOTIONAL" })), "ignored");
  assert.equal(toChange(event("EXPIRATION", { product_id: "juango.pass_180" })), "ignored");
});

test("密鑰不對、沒設密鑰、不是事件：都不寫資料庫", async () => {
  const { db, calls } = setup();
  assert.equal((await handle(post(event("RENEWAL"), "Bearer wrong"), db, env())).status, 401);
  assert.equal((await handle(post(event("RENEWAL")), db, () => undefined)).status, 500);
  assert.equal((await handle(post(null), db, env())).status, 400);
  assert.equal((await handle(post({ type: "RENEWAL" }), db, env())).status, 400);
  assert.equal(calls.length, 0);
});

test("寫入成功 200；資料庫失敗 500 讓 RevenueCat 重送；沙盒可以關掉", async () => {
  const ok = setup();
  assert.equal((await handle(post(event("RENEWAL")), ok.db, env())).status, 200);
  assert.equal(ok.calls.length, 1);
  assert.equal((await handle(post(event("RENEWAL")), setup("x", { message: "boom" }).db, env())).status, 500);
  const sandbox = setup();
  const r = await handle(post(event("RENEWAL", { environment: "SANDBOX" })), sandbox.db, env({ STORE_SANDBOX: "ignore" }));
  assert.equal((await r.json()).result, "ignored");
  assert.equal(sandbox.calls.length, 0);
});
