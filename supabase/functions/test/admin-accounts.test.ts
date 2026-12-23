// 後台成員帳號（66）：真的 SQL（PGlite）＋三個函式。設定方法見 store-sql.test.ts。
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { handle as admin } from "../beta-admin/handler.ts";
import { handle as monitor } from "../admin-monitor/handler.ts";
import { handle as data } from "../admin-data/handler.ts";
import type { Db } from "../_shared/db.ts";

const path = process.env.PGLITE, skip = path ? false : "沒設 PGLITE";
const KEY = "a-long-enough-admin-key", env = (k: string) => ({ BETA_ADMIN_KEY: KEY, ADMIN_DEVICE_KEYS: "a:b" } as Record<string, string>)[k];

async function setup() {
  const { PGlite } = await import(pathToFileURL(path!).href);
  const pg = new PGlite();
  await pg.exec("create role anon; create role authenticated; create role service_role; create schema 管理");
  const sql = readFileSync(new URL("../../66_後台帳號.sql", import.meta.url), "utf8");
  await pg.exec(sql); await pg.exec(sql);
  const hits = new Map<string, number>(), other: string[] = [];
  const db = {
    async rpc(fn: string, a: Record<string, unknown> = {}) {
      if (fn === "beta_rate_hit") {
        const k = `${a.p_ip_hash}${a.p_kind}`, n = hits.get(k) ?? 0;
        hits.set(k, n + 1);
        return { data: n < (a.p_limit as number), error: null };
      }
      if (fn.startsWith("adm_")) {
        const keys = Object.keys(a);
        const r = await pg.query(`select public.${fn}(${keys.map((k, i) => `${k} => $${i + 1}`).join(", ")}) x`, keys.map((k) => a[k]));
        return { data: (r.rows[0] as { x: unknown }).x, error: null };
      }
      other.push(fn);
      if (fn === "admin_review_list") return { data: { books: [], names: [], promo: [{ email: "p@example.com" }], reported: [{ name: "x", email: "r@example.com" }] }, error: null };
      return { data: fn === "admin_name_decide" ? "完成" : {}, error: null };
    },
  } as unknown as Db;
  const call = async (h: typeof admin | typeof monitor, b: object, key = "", ip = "1.1.1.1") => {
    const r = await (h as any)(new Request("https://x.test/", { method: "POST", headers: { "content-type": "application/json", "x-admin-key": key, "x-forwarded-for": ip }, body: JSON.stringify(b) }), db, env, null);
    return { status: r.status, ...(await r.json()) };
  };
  return { pg, call, other, one: async (q: string) => (await pg.query(q)).rows[0] as any };
}

test("成員帳號：新增、第一次要改密碼、只能做清單裡的事、停用馬上失效", { skip }, async () => {
  const { pg, call, other, one } = await setup();
  assert.equal((await call(admin, { action: "account_add", username: "admin" }, KEY)).error, "invalid");
  assert.equal((await call(admin, { action: "account_add", username: "a b" }, KEY)).error, "invalid");
  const made = await call(admin, { action: "account_add", username: " Amy " }, KEY);
  assert.match(made.password, /^[a-km-np-z2-9]{14}$/);
  assert.equal((await call(admin, { action: "account_add", username: "amy" }, KEY)).error, "duplicate");
  const row = await one("select * from 管理.adm_accounts");
  assert.ok(!JSON.stringify(row).includes(made.password));

  const wrong = await call(admin, { action: "login", username: "amy", password: "nope" }), none = await call(admin, { action: "login", username: "bob", password: "nope" });
  assert.deepEqual([wrong.status, wrong.message], [none.status, none.message]);
  assert.equal(wrong.error, "unauthorized");
  const a = await call(admin, { action: "login", username: "AMY", password: made.password });
  assert.equal(a.must_change, true);
  assert.equal(await one("select count(*)::int n from 管理.adm_sessions where token_hash like 'adms%'").then((r) => r.n), 0);   // 不存原本的代碼

  // 還沒改密碼：什麼都不能看
  assert.equal((await call(monitor, { action: "stats" }, a.token)).error, "must_change");
  assert.equal((await call(admin, { action: "reviews" }, a.token)).error, "must_change");
  assert.deepEqual(await call(monitor, { action: "verify" }, a.token), { status: 200, ok: true, name: "amy", owner: false, must_change: true });
  assert.match((await call(admin, { action: "password", old: made.password, new: "short" }, a.token)).message, /10 至 100/);
  assert.match((await call(admin, { action: "password", old: "bad", new: "a-better-password" }, a.token)).message, /目前密碼錯誤/);
  const second = await call(admin, { action: "login", username: "amy", password: made.password });
  assert.equal((await call(admin, { action: "password", old: made.password, new: "a-better-password" }, a.token)).ok, true);
  assert.equal((await call(monitor, { action: "verify" }, second.token)).error, "unauthorized");   // 其他裝置登出
  assert.equal((await call(admin, { action: "login", username: "amy", password: made.password })).error, "unauthorized");

  // 能做的
  assert.equal((await call(monitor, { action: "stats" }, a.token)).ok, true);
  const seen = await call(admin, { action: "reviews" }, a.token);
  assert.deepEqual([seen.promo, seen.reported], [[], [{ name: "x" }]]);
  assert.equal((await call(admin, { action: "reviews" }, KEY)).promo.length, 1);
  assert.equal((await call(admin, { action: "name", text: "壞名字", bad: true }, a.token)).ok, true);
  // 不能做的：一個一個試，資料庫都不能被叫到
  const before = other.length;
  for (const action of ["promo", "promo_proof", "rank_lock", "announces", "announce", "announce_all", "announce_again", "announce_cancel", "events", "event_save", "event_test", "event_release", "event_stop",
    "event_resume", "event_delete", "event_count", "accounts", "account_add", "account_reset", "account_disable", "whatever", undefined]) {
    assert.equal((await call(admin, { action, username: "eve", id: 1 }, a.token)).error, "forbidden", String(action));
  }
  for (const action of ["players", "api_usage", "battles", "system", "versions", "table", "person", "mail", undefined]) assert.equal((await call(monitor, { action }, a.token)).error, "forbidden", String(action));
  for (const action of ["tables", "rows", "delete", "pro", "verify"]) assert.equal((await call(data as any, { action }, a.token)).error, "forbidden");
  assert.equal(other.length, before);

  // 誰做的都記下來，密碼不會進去
  const list = await call(admin, { action: "accounts" }, KEY);
  assert.deepEqual(list.log.map((x: any) => [x.username, x.action, x.target]), [["amy", "name", "壞名字"], ["amy", "password", ""], ["admin", "account_add", "amy"]]);
  assert.ok(!JSON.stringify(list).match(/salt|hash|better-password/));

  await call(admin, { action: "account_disable", username: "amy", disabled: true }, KEY);
  assert.equal((await call(monitor, { action: "stats" }, a.token)).error, "unauthorized");
  assert.equal((await call(admin, { action: "login", username: "amy", password: "a-better-password" })).error, "unauthorized");
  await call(admin, { action: "account_disable", username: "amy", disabled: false }, KEY);
  const back = await call(admin, { action: "login", username: "amy", password: "a-better-password" });
  assert.equal(back.must_change, false);
  const reset = await call(admin, { action: "account_reset", username: "amy" }, KEY);
  assert.equal((await call(monitor, { action: "stats" }, back.token)).error, "unauthorized");
  const again = await call(admin, { action: "login", username: "amy", password: reset.password });
  assert.equal(again.must_change, true);
  await call(admin, { action: "logout" }, again.token);
  assert.equal((await call(monitor, { action: "verify" }, again.token)).error, "unauthorized");
  assert.equal((await call(admin, { action: "account_reset", username: "nobody" }, KEY)).error, "not_found");
  await pg.exec("update 管理.adm_sessions set expires_at = now() - interval '1 second'");

  for (const role of ["anon", "authenticated"]) {
    assert.equal((await one(`select bool_or(has_function_privilege('${role}', p.oid, 'execute')) x from pg_proc p where proname like 'adm\\_%'`)).x, false);
  }
  assert.equal((await one("select has_table_privilege('service_role', '管理.adm_accounts', 'select') x")).x, false);
});

test("登入：換 IP 也不能一直猜同一個帳號；成員的次數照帳號算", { skip }, async () => {
  const { call } = await setup();
  const { password } = await call(admin, { action: "account_add", username: "amy" }, KEY);
  for (let i = 0; i < 20; i++) assert.equal((await call(admin, { action: "login", username: "amy", password: "" }, "", `2.2.2.${i}`)).error, "unauthorized");
  assert.equal((await call(admin, { action: "login", username: "amy", password }, "", "3.3.3.3")).error, "rate");
  await call(admin, { action: "account_add", username: "bob" }, KEY);
  const r = await call(admin, { action: "account_reset", username: "bob" }, KEY), b = await call(admin, { action: "login", username: "bob", password: r.password });
  for (let i = 0; i < 300; i++) await call(monitor, { action: "verify" }, KEY);
  assert.equal((await call(monitor, { action: "verify" }, KEY)).error, "rate");
  assert.equal((await call(monitor, { action: "verify" }, b.token)).ok, true);
});
