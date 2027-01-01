// 後台成員帳號（66）：真的 SQL（PGlite）＋三個函式。設定方法見 store-sql.test.ts。
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { handle as admin } from "../beta-admin/handler.ts";
import { handle as monitor } from "../admin-monitor/handler.ts";
import { handle as data } from "../admin-data/handler.ts";
import type { Db } from "../_shared/db.ts";
import { PERMS } from "../_shared/admin-auth.ts";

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
      if (fn.startsWith("adm_") || fn.startsWith("ai_credit")) {
        const keys = Object.keys(a);
        const r = await pg.query(`select public.${fn}(${keys.map((k, i) => `${k} => $${i + 1}`).join(", ")}) x`, keys.map((k) => a[k]));
        return { data: (r.rows[0] as { x: unknown }).x, error: null };
      }
      other.push(fn);
      if (fn === "admin_reports") return { data: { total: 1, rows: [{ id: 1, name: "x", email: "r@example.com", pid: "P1" }] }, error: null };
      if (fn === "admin_reviews") return { data: { books: [], names: [], promo: [{ email: "p@example.com" }], reported: [{ name: "x", email: "r@example.com" }] }, error: null };
      return { data: fn === "admin_name_decide" ? "完成" : {}, error: null };
    },
  } as unknown as Db;
  const call = async (h: typeof admin | typeof monitor, b: object, key = "", ip = "1.1.1.1") => {
    const r = await (h as any)(new Request("https://x.test/", { method: "POST", headers: { "content-type": "application/json", "x-admin-key": key, "x-forwarded-for": ip }, body: JSON.stringify(b) }), db, env, null);
    return { status: r.status, ...(await r.json()) };
  };
  return { pg, call, other, hits, one: async (q: string) => (await pg.query(q)).rows[0] as any };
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
  assert.deepEqual(await call(monitor, { action: "verify" }, a.token), { status: 200, ok: true, name: "amy", owner: false, must_change: true, perms: ["reports", "books", "names", "apply", "grant", "invite"] });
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
    "event_resume", "event_delete", "event_count", "accounts", "account_add", "account_reset", "account_disable", "account_perms", "account_logout", "account_delete", "settings", "setting_save", "whatever", undefined]) {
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

test("成員權限逐項開關：開了才能做，關掉馬上不行；改不到自己、開不了管理員才有的；登出、刪除", { skip }, async () => {
  const { call, hits } = await setup();
  const made = await call(admin, { action: "account_add", username: "amy" }, KEY);
  const a = await call(admin, { action: "login", username: "amy", password: made.password });
  await call(admin, { action: "password", old: made.password, new: "a-better-password" }, a.token);
  const set = (perms: unknown) => call(admin, { action: "account_perms", username: "amy", perms }, KEY);
  // 每個權限單獨開：只有那一項的動作過得了權限檢查
  const all: Record<string, string[]> = Object.fromEntries(Object.entries(PERMS).map(([k, v]) => [k, [...v]]));
  const monitorOnly = new Set(["reports", "players", "versions", "api_usage", "person", "mail", "battles", "system"]);
  const every = [...new Set(Object.values(all).flat())];
  for (const [perm, mine] of Object.entries(all)) {
    hits.clear();   // 次數限制另外測
    assert.equal((await set([perm])).ok, true, perm);
    for (const action of every) {
      const r = await call(monitorOnly.has(action) ? monitor : admin, { action }, a.token);
      assert.equal(r.error === "forbidden", !mine.includes(action), `${perm} ${action}`);
    }
    for (const action of ["accounts", "account_perms", "settings", "setting_save", "ai_credit", "ai_credit_set"]) assert.equal((await call(admin, { action, username: "amy", perms: ["users"], key: "ai_day", value: 1 }, a.token)).error, "forbidden");
    assert.equal((await call(monitor, { action: "table", table: "" }, a.token)).error, "forbidden");
    // 資料表：有 data 權限才能看（這裡沒有簽名，過了權限會停在裝置檢查），改、刪、新增都不行
    for (const action of ["tables", "rows", "row"]) assert.equal((await call(data as any, { action }, a.token)).error, perm === "data" ? "device" : "forbidden", `${perm} ${action}`);
    for (const action of ["insert", "update", "delete", "restore", "pro", "ban", "notify", "push", "別的", undefined]) assert.equal((await call(data as any, { action }, a.token)).error, "forbidden", `${perm} ${action}`);
    assert.equal((await call(monitor, { action: "stats" }, a.token)).ok, true);
  }
  // 審核清單只給有權限的那幾段；Email 要能看使用者
  await set(["promo"]);
  let r = await call(admin, { action: "reviews" }, a.token);
  assert.deepEqual([r.promo.length, r.reported], [1, []]);
  await set(["reports"]); assert.deepEqual((await call(monitor, { action: "reports" }, a.token)).data.rows, [{ id: 1, name: "x" }]);
  await set(["reports", "users"]); assert.equal((await call(monitor, { action: "reports" }, a.token)).data.rows[0].email, "r@example.com");
  await set(["names", "users"]);
  r = await call(admin, { action: "reviews" }, a.token);
  assert.deepEqual([r.promo, r.reported], [[], [{ name: "x", email: "r@example.com" }]]);
  // 通知回報者要另外開
  await set(["reports"]);
  const tell = { action: "report", table: "contact_messages", id: "1", status: "working", notify: { title: "a", body: "b" } };
  assert.equal((await call(admin, tell, a.token)).error, "forbidden");
  await set(["reports", "reply"]);
  assert.notEqual((await call(admin, tell, a.token)).error, "forbidden");

  for (const bad of [["owner"], ["accounts"], ["toString"], "users", [1], undefined]) assert.equal((await set(bad)).error, "invalid", String(bad));
  assert.equal((await call(admin, { action: "account_perms", username: "nobody", perms: [] }, KEY)).error, "not_found");
  assert.deepEqual((await call(monitor, { action: "verify" }, a.token)).perms, ["reports", "reply"]);
  assert.deepEqual((await call(admin, { action: "accounts" }, KEY)).accounts.map((x: any) => [x.username, x.perms, x.devices]), [["amy", ["reports", "reply"], 1]]);

  assert.equal((await call(admin, { action: "account_logout", username: "amy" }, KEY)).ok, true);
  assert.equal((await call(monitor, { action: "stats" }, a.token)).error, "unauthorized");
  const b = await call(admin, { action: "login", username: "amy", password: "a-better-password" });
  assert.equal((await call(admin, { action: "account_delete", username: "amy" }, KEY)).ok, true);
  assert.equal((await call(monitor, { action: "stats" }, b.token)).error, "unauthorized");
  assert.equal((await call(admin, { action: "account_delete", username: "amy" }, KEY)).error, "not_found");
  assert.ok((await call(admin, { action: "accounts" }, KEY)).log.some((x: any) => x.action === "account_delete" && x.target === "amy"));   // 紀錄留著
});

test("系統設定：管理員能讀能改，留紀錄；超出範圍擋下", { skip }, async () => {
  const { pg, call } = await setup();
  await pg.exec(readFileSync(new URL("../../68_後台設定.sql", import.meta.url), "utf8"));
  assert.equal((await call(admin, { action: "settings" }, KEY)).settings.auto_pro_daily.value, 20);
  assert.equal((await call(admin, { action: "setting_save", key: "auto_pro_daily", value: 5 }, KEY)).settings.auto_pro_daily.value, 5);
  for (const bad of [{ key: "auto_pro", value: 2 }, { key: "x", value: 1 }, { key: "ai_day", value: 1.5 }, { key: "ai_day", value: "9" }]) assert.equal((await call(admin, { action: "setting_save", ...bad }, KEY)).error, "invalid");
  assert.deepEqual((await call(admin, { action: "accounts" }, KEY)).log.map((x: any) => [x.action, x.target]), [["setting_save", "auto_pro_daily 5"]]);
});

test("Claude API 餘額：填餘額、減花費、加儲值；餘額不足的記號；留紀錄", { skip }, async () => {
  const { pg, call } = await setup();
  const file = readFileSync(new URL("../../69_AI餘額.sql", import.meta.url), "utf8");
  await pg.exec(file); await pg.exec(file);   // 可重跑
  const get = async () => (await call(admin, { action: "ai_credit" }, KEY)).credit;
  const set = (micros: unknown, add: unknown = false) => call(admin, { action: "ai_credit_set", micros, add }, KEY);
  const spend = (source: string, n: number) => pg.query("select ai_spent($1, $2)", [source, n]);
  await spend("words", 900);   // 填餘額之前的不算
  assert.equal((await get()).left, null);
  assert.equal((await set(5_000_000, true)).error, "invalid");   // 還沒有餘額，不能加儲值
  assert.equal((await set(5_000_000)).credit.left, 5_000_000);
  await spend("words", 75); await spend("words", 75); await spend("analysis", 4212);
  let c = await get();
  assert.deepEqual([c.left, c.today, c.week, c.month], [4_995_638, 5262, 5262, 5262]);
  assert.deepEqual(c.sources, [{ source: "analysis", calls: 1, micros: 4212 }, { source: "words", calls: 3, micros: 1050 }]);
  assert.equal((await set(20_000_000, true)).credit.left, 24_995_638);
  await pg.query("select ai_credit_out()"); assert.ok((await get()).out_at);
  await spend("names", 10); c = await get(); assert.deepEqual([c.out_at, c.left], [null, 24_995_628]);
  assert.equal((await set(1_000_000)).credit.left, 1_000_000);   // 校正：從現在重新算
  await spend("review", 1_000_500); assert.equal((await get()).left, -500);
  await pg.query("update 管理.ai_ledger set day = day - 8 where source = 'review'"); c = await get();
  assert.deepEqual([c.week, c.month, c.left], [5272, 1_005_772, -500]);
  for (const bad of [[-1], [1.5], ["5"], [undefined], [10_000_000_001], [0, true], [5, "yes"]]) assert.equal((await set(bad[0], bad.length > 1 ? bad[1] : false)).error, "invalid", String(bad));
  assert.deepEqual((await call(admin, { action: "accounts" }, KEY)).log.map((x: any) => x.target), ["US$1", "+US$20", "US$5"]);
  for (const f of ["ai_spent('x', 1)", "ai_credit()", "ai_credit_set(1, false)", "ai_credit_out()"]) {
    await pg.exec("set role authenticated"); await assert.rejects(pg.query(`select ${f}`), /permission denied/); await pg.exec("reset role");
  }
});
