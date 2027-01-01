// 活動直接開 Pro：promo-claim handler → 真的 SQL（17、56、73、12、29）。用 PGlite，跟 store-sql.test.ts 一樣：
//   PGLITE=<放 @electric-sql/pglite 的資料夾>/node_modules/@electric-sql/pglite/dist/index.js node --test supabase/functions/test/
// 沒設 PGLITE 就略過。
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { handle as claim } from "../promo-claim/handler.ts";
import { handle as webhook } from "../revenuecat-webhook/handler.ts";
import { sha256 } from "../_shared/http.ts";
import type { Db } from "../_shared/db.ts";
import { DAY, event, NOW, U1, U2 } from "./store-events.ts";

const path = process.env.PGLITE;
const skip = path ? false : "沒設 PGLITE";
const sql = (f: string) => readFileSync(new URL(`../../${f}`, import.meta.url), "utf8");
const in1y = (n = 1) => { const d = new Date(NOW); d.setFullYear(d.getFullYear() + n); return d.getTime(); };
const AUTH = "Bearer test-webhook-secret-123456";

const STUBS = `
create role anon; create role authenticated; create role service_role;
create schema auth; create schema storage;
create table storage.buckets (id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);
create table auth.users (id uuid primary key, email text, created_at timestamptz not null default now());
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
create table public.entitlements (
  user_id uuid not null references auth.users on delete cascade, entitlement text not null, primary key (user_id, entitlement),
  source text not null check (source in ('app_store', 'play_store', 'promo')), product_id text,
  status text not null check (status in ('active', 'grace', 'canceled', 'expired')),
  expires_at timestamptz not null, updated_at timestamptz not null default now());
create table public.juango_dev_testers (user_id uuid);
`;

async function setup() {
  const { PGlite } = await import(pathToFileURL(path!).href);
  const pg = new PGlite();
  await pg.exec(STUBS);
  const s56 = sql("56_申請自動化.sql").match(/alter table public\.promo_claims add column[^;]*;/g)!.join("\n");
  for (const f of ["17_社群活動.sql", "12_訂閱.sql", "29_商店訂閱.sql"]) await pg.exec(sql(f));
  await pg.exec(s56);
  await pg.exec(sql("73_活動直接開Pro.sql"));
  await pg.exec(sql("73_活動直接開Pro.sql")); // 可重跑
  await pg.exec(`insert into promo_campaigns (id, quota, starts_at, ends_at) values ('social_2026', 200, now() - interval '1 day', now() + interval '200 days')`);
  await pg.query("insert into auth.users (id, email) values ($1, 'Alice@Example.com'), ($2, 'bob@example.com')", [U1, U2]);
  const db = {
    async rpc(fn: string, a: Record<string, unknown> = {}) {
      try {
        const keys = Object.keys(a);
        const r = await pg.query(`select public.${fn}(${keys.map((k, i) => `${k} => $${i + 1}`).join(", ")}) as x`, keys.map((k) => a[k]));
        return { data: r.rows[0].x, error: null };
      } catch (e) { return { data: null, error: { message: String(e) } }; }
    },
  } as unknown as Db;
  let n = 0;
  const claimRow = async (email: string, o: { app?: string; expired?: boolean } = {}) => {
    n++;
    const token = String(n).repeat(43).slice(0, 43);
    await pg.query(`insert into promo_claims (campaign, email, post_url, post_platform, likes, views, app, device, status, token_hash, token_expires_at)
      values ('social_2026', $1, $2, 'tiktok', 200, 0, $3, 'ios', 'sent', $4, now() + ($5 || ' days')::interval)`,
      [email, `https://www.tiktok.com/@a/video/${n}00000`, o.app ?? "juango", await sha256(token), o.expired ? "-1" : "30"]);
    return token;
  };
  const env = (k: string) => ({ PROMO_IP_SALT: "salt" } as Record<string, string>)[k];
  const req = (b: unknown) => new Request("https://x.test/promo-claim", { method: "POST", headers: { "content-type": "application/json", origin: "https://howweichi.me", "x-forwarded-for": "1.1.1.1" }, body: JSON.stringify(b) });
  const call = async (b: unknown) => { const r = await claim(req(b), db, env); return { http: r.status, ...(await r.json()) }; };
  const proEnd = async (u: string) => Date.parse((await pg.query("select juango_pro_expires_at($1::uuid) e", [u])).rows[0].e as string);
  const ent = async (u: string) => (await pg.query("select source, product_id, status, expires_at from entitlements where user_id = $1", [u])).rows[0] as any;
  return { pg, db, claimRow, call, proEnd, ent };
}
const near = (a: number, b: number) => assert.ok(Math.abs(a - b) < 60_000, `${new Date(a).toISOString()} != ${new Date(b).toISOString()}`);

test("開一年 Pro；再按不重複加；Email 大小寫不影響", { skip }, async () => {
  const { claimRow, call, proEnd, ent, pg } = await setup();
  const t = await claimRow("alice@example.com");
  assert.deepEqual(await call({ token: t, peek: true }), { http: 200, status: "fresh", app: "juango", email: "alice@example.com" });
  const r = await call({ token: t, email: "ALICE@example.com" });
  assert.equal(r.http, 200); assert.equal(r.status, "granted"); assert.equal(r.already, false);
  near(Date.parse(r.expires_at), in1y());
  near(await proEnd(U1), in1y());
  const e = await ent(U1);
  assert.equal(e.source, "promo"); assert.equal(e.product_id, "promo_social_2026"); assert.equal(e.status, "active");
  const again = await call({ token: t, email: "bob@example.com" });
  assert.equal(again.already, true); assert.equal(again.expires_at, r.expires_at);
  assert.equal((await pg.query("select count(*)::int n from entitlements where user_id = $1", [U2])).rows[0].n, 0, "第二次按不會開給別人");
  const c = (await pg.query("select status, pro_user_id from promo_claims where token_hash = $1", [await sha256(t)])).rows[0] as any;
  assert.equal(c.status, "redeemed"); assert.equal(c.pro_user_id, U1);
});

test("找不到帳號不消耗連結；過期；不是捲字；同一個帳號只能領一次", { skip }, async () => {
  const { claimRow, call, pg } = await setup();
  const t = await claimRow("carol@example.com");
  const r = await call({ token: t, email: "carol@example.com" });
  assert.equal(r.http, 409); assert.equal(r.error, "no_account");
  assert.equal((await call({ token: t, peek: true })).status, "fresh", "連結還能用");
  assert.equal((await call({ token: await claimRow("e1@example.com", { expired: true }), email: "alice@example.com" })).error, "expired");
  assert.equal((await call({ token: await claimRow("e2@example.com", { app: "lingo" }), email: "alice@example.com" })).error, "invalid");
  assert.equal((await call({ token: t, email: "alice@example.com" })).status, "granted", "carol 的連結用 alice 的帳號領");
  const t2 = await claimRow("dave@example.com");
  const dup = await call({ token: t2, email: "alice@example.com" });
  assert.equal(dup.http, 409); assert.equal(dup.error, "used_account");
  assert.equal((await pg.query("select status from promo_claims where token_hash = $1", [await sha256(t2)])).rows[0].status, "sent");
});

test("已經有更久的 Pro（含 canceled）不縮短；expired 的會換新", { skip }, async () => {
  const { claimRow, call, proEnd, ent, pg } = await setup();
  const far = new Date(in1y(2)).toISOString();
  await pg.query("insert into entitlements (user_id, entitlement, source, product_id, status, expires_at) values ($1, 'juango_pro', 'promo', 'beta_tester', 'active', $2)", [U1, far]);
  const r = await call({ token: await claimRow("alice@example.com"), email: "alice@example.com" });
  assert.equal(r.status, "granted");
  assert.equal(new Date((await ent(U1)).expires_at).toISOString(), far, "沒被縮短");
  near(await proEnd(U1), in1y(2));
  await pg.query("insert into entitlements (user_id, entitlement, source, status, expires_at) values ($1, 'juango_pro', 'promo', 'expired', now() + interval '400 days')", [U2]);
  await pg.query("insert into auth.users (id, email) values ('33333333-3333-4333-8333-333333333333', 'cara@example.com')");
  const far3 = new Date(in1y(3)).toISOString();
  await pg.query("insert into entitlements (user_id, entitlement, source, status, expires_at) values ('33333333-3333-4333-8333-333333333333', 'juango_pro', 'app_store', 'canceled', $1)", [far3]);
  await call({ token: await claimRow("cara@example.com"), email: "cara@example.com" });
  const c3 = await ent("33333333-3333-4333-8333-333333333333");
  assert.equal(c3.status, "canceled"); assert.equal(new Date(c3.expires_at).toISOString(), far3, "canceled 但更久的不縮短");
  await call({ token: await claimRow("bob@example.com"), email: "bob@example.com" });
  const b = await ent(U2);
  assert.equal(b.status, "active"); near(Date.parse(b.expires_at), in1y());
});

test("開通後再訂閱：到期日取最晚的；訂閱到期後活動的 Pro 還在", { skip }, async () => {
  const { claimRow, call, proEnd, pg } = await setup();
  await call({ token: await claimRow("alice@example.com"), email: "alice@example.com" });
  const db = { async rpc(_f: string, a: { p: unknown }) {
    try { return { data: (await pg.query("select juango_store_apply($1::jsonb) as x", [JSON.stringify(a.p)])).rows[0].x, error: null }; }
    catch (e) { return { data: null, error: { message: String(e) } }; }
  } } as unknown as Db;
  const send = async (ev: unknown) => (await (await webhook(new Request("http://x/", { method: "POST", headers: { authorization: AUTH }, body: JSON.stringify({ event: ev }) }), db, () => AUTH)).json()).result;
  assert.equal(await send(event("INITIAL_PURCHASE", { product_id: "juango.pro_yearly", expiration_at_ms: in1y(2) })), "applied");
  near(await proEnd(U1), in1y(2));
  assert.equal(await send(event("EXPIRATION", { product_id: "juango.pro_yearly", expiration_at_ms: NOW - DAY })), "applied");
  near(await proEnd(U1), in1y());
});

test("權限：只有 service_role 能開 Pro", { skip }, async () => {
  const { pg } = await setup();
  for (const role of ["anon", "authenticated"]) {
    const r = (await pg.query("select has_function_privilege($1, 'public.promo_grant_pro(text, text)', 'execute') a, has_function_privilege($1, 'public.promo_claim_lookup(text)', 'execute') b", [role])).rows[0] as any;
    assert.equal(r.a, false, role); assert.equal(r.b, false, role);
  }
  assert.equal((await pg.query("select has_function_privilege('service_role', 'public.promo_grant_pro(text, text)', 'execute') a")).rows[0].a, true);
});
