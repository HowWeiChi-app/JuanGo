// 雲端 AI 額度（50_AI額度.sql）：用 PGlite 跑真的 SQL，跑法見 store-sql.test.ts。沒設 PGLITE 就略過
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

const path = process.env.PGLITE;
const skip = path ? false : "沒設 PGLITE";
const sql = (f: string) => readFileSync(new URL(`../../${f}`, import.meta.url), "utf8");
const U = "00000000-0000-0000-0000-000000000001", FREE = "00000000-0000-0000-0000-000000000002";

async function setup(now = "2026-12-30 10:00+08") {
  const { PGlite } = await import(pathToFileURL(path!).href);
  const pg = new PGlite();
  await pg.exec(`
    create role anon; create role authenticated; create role service_role;
    create schema auth; create table auth.users (id uuid primary key);
    create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
    create function public.has_pro(p_user uuid, p_app text default 'juango_pro') returns boolean language sql as $$ select p_user = '${U}' $$;
    insert into auth.users values ('${U}'), ('${FREE}');`);
  const s12 = sql("12_訂閱.sql"), from = s12.indexOf("create table if not exists public.juango_ai_usage");
  await pg.exec(s12.slice(from, s12.indexOf("revoke all on function public.ai_take", from)));
  await pg.exec(sql("42_AI扣次.sql"));
  await pg.exec("create schema 管理"); await pg.exec(sql("68_後台設定.sql"));   // ai_limits 讀這裡的次數
  // now() 換成測試指定的時間
  await pg.exec(`create schema fake; create function fake.now() returns timestamptz language sql stable as $$ select current_setting('test.now')::timestamptz $$;`);
  const file = sql("50_AI額度.sql").replaceAll("now()", "fake.now()");
  await pg.exec(file); await pg.exec(file);   // 可重跑
  const at = (t: string) => pg.query("select set_config('test.now', $1, false)", [t]);
  await at(now);
  const one = async (q: string, a: unknown[] = []) => (await pg.query(q, a)).rows[0].x;
  const day = () => one("select to_char(fake.now() at time zone 'Asia/Taipei', 'YYYY-MM-DD') as x");
  return {
    pg, at, day,
    reserve: (n: number, u = U) => one("select ai_reserve($1, $2) as x", [u, n]),
    settle: (d: unknown, reserved: number, actual: number) => pg.query("select ai_settle($1, $2, $3, $4)", [U, d, reserved, actual]),
    use: (n: number) => one("select ai_use($1, $2) as x", [U, n]),
    unuse: (n: number) => pg.query("select ai_unuse($1, $2)", [U, n]),
    quota: async (u: string | null = U) => { await pg.query("select set_config('test.uid', $1, false)", [u ?? ""]); return one("select ai_quota() as x"); },
  };
}

// 每天 100×75×¾ = 5625 微美元，每週 28125
test("還有剩就能預扣，用超過就擋；隔天重置", { skip }, async () => {
  const s = await setup();
  assert.equal(await s.reserve(1, FREE), "not_pro");
  assert.equal(await s.reserve(5000), "2026-12-30");
  assert.equal(await s.reserve(30_000), "2026-12-30");   // 剩一點也能問
  assert.equal(await s.reserve(1), "quota_week");
  await s.settle("2026-12-30", 30_000, 100);
  assert.equal((await s.quota()).day.used, 5100);
  assert.equal(await s.reserve(525), "2026-12-30");
  assert.equal(await s.reserve(1), "quota_day");
  await s.at("2026-12-31 00:00+08");
  assert.equal(await s.reserve(1), "2026-12-31");
});

test("每週上限，星期一重置；跨年不受舊的每月紀錄影響", { skip }, async () => {
  const s = await setup("2026-12-28 09:00+08");   // 星期一
  await s.pg.query("insert into juango_ai_usage (user_id, month, calls, micros) values ($1, '2026-12', 300, 99999), ($1, '2027-01', 300, 99999), ($1, '2026-12-27', 100, 5625)", [U]);
  for (const d of ["2026-12-28", "2026-12-29", "2026-12-30", "2026-12-31", "2027-01-01"]) {
    await s.at(`${d} 12:00+08`);
    assert.equal(await s.reserve(5625), d, d);
  }
  await s.at("2027-01-02 12:00+08");
  assert.equal(await s.reserve(1), "quota_week");
  await s.at("2027-01-03 23:59+08");
  assert.equal(await s.reserve(1), "quota_week");
  await s.at("2027-01-04 00:00+08");
  assert.equal(await s.reserve(1), "2027-01-04");
});

test("結算記回預扣那天；全退的不算次數", { skip }, async () => {
  const s = await setup("2026-12-30 23:59+08");
  const d = await s.reserve(300);
  await s.at("2026-12-31 00:01+08");
  await s.settle(d, 300, 80);
  const q = await s.quota();
  assert.deepEqual([q.day.used, q.week.used], [0, 80]);
  await s.settle(d, 80, 0);
  assert.equal((await s.quota()).week.used, 0);
  assert.equal((await s.pg.query("select calls as x from juango_ai_usage where user_id = $1", [U])).rows[0].x, 0);
});

test("舊版 function 的 ai_use／ai_unuse：一次算查一個字的花費", { skip }, async () => {
  const s = await setup("2026-12-30 23:59+08");
  assert.equal(await s.use(10), "ok");
  await s.unuse(4);
  assert.equal((await s.quota()).day.used, 450);
  await s.at("2026-12-31 00:01+08");
  await s.unuse(5);
  const q = await s.quota();
  assert.deepEqual([q.day.used, q.week.used], [0, 75]);
});

test("App 看到的用量、上限和重置時間", { skip }, async () => {
  const s = await setup();
  await s.reserve(1800);
  const sec = (t: string) => new Date(t).getTime() / 1000;
  assert.deepEqual(await s.quota(), {
    day: { used: 1800, limit: 5625, resets_at: sec("2026-12-31T00:00+08:00") },
    week: { used: 1800, limit: 28125, resets_at: sec("2027-01-04T00:00+08:00") },
  });
  assert.equal(await s.quota(null), null);
  // 舊的函式還能用（換版期間）
  assert.equal((await s.pg.query("select ai_take($1, 300, 3) as x", [U])).rows[0].x, "ok");
  assert.equal((await s.quota()).day.used, 1800);
});

test("錯因分析一週 2 次：不扣花費額度、花費額度滿了也能做、退回會還、下週重算", { skip }, async () => {
  const s = await setup("2026-12-28 09:00+08");   // 星期一
  const take = (u = U) => s.pg.query("select ai_analysis_reserve($1) as x", [u]).then((r: any) => r.rows[0].x);
  assert.equal(await take(FREE), "not_pro");
  assert.equal(await s.reserve(30_000), "2026-12-28");            // 花費額度用滿
  assert.equal(await take(), "2026-12-28");
  assert.equal((await s.quota()).week.used, 30_000);              // 分析沒有加到花費上
  await s.at("2026-12-30 09:00+08");
  assert.equal(await take(), "2026-12-30");
  assert.equal(await take(), "quota_analysis");                   // 跨天合計
  await s.pg.query("select ai_analysis_refund($1, '2026-12-30')", [U]);
  assert.equal(await take(), "2026-12-30");
  await s.at("2027-01-04 00:00+08");                              // 下週一
  assert.equal(await take(), "2027-01-04");
  const rows = (await s.pg.query("select month, micros, analyses from juango_ai_usage where user_id = $1 order by month", [U])).rows;
  assert.deepEqual(rows.map((r: any) => [r.month, r.micros, r.analyses]), [["2026-12-28", 30000, 1], ["2026-12-30", 0, 1], ["2027-01-04", 0, 1]]);
});

test("後台改 AI 次數上限：馬上生效；超出範圍或沒有的設定改不了；一般帳號叫不到", { skip }, async () => {
  const { pg, quota } = await setup();
  const one = async (q: string) => ((await pg.query(q)).rows[0] as any).x;
  const day = (await quota()).day.limit;
  assert.equal(await one("select adm_setting_save('ai_day', 50) x"), true);
  assert.deepEqual([(await quota()).day.limit, (await quota()).week.limit], [Math.floor(day / 2), day * 5]);
  for (const bad of ["'ai_day', 1001", "'ai_day', -1", "'nope', 1", "'auto_pro', 2"]) assert.equal(await one(`select adm_setting_save(${bad}) x`), false, bad);
  assert.deepEqual((await one("select adm_settings() x")).ai_day, { value: 50, def: 100, min: 0, max: 1000 });
  assert.equal(await one("select adm_setting('ai_week') x"), 500);
  for (const role of ["anon", "authenticated"]) assert.equal(await one(`select bool_or(has_function_privilege('${role}', p.oid, 'execute')) x from pg_proc p where proname like 'adm\\_%'`), false);
});

test("總開關關掉：單字和錯因分析都停，不扣額度", { skip }, async () => {
  const s = await setup();
  const one = async (q: string) => (await s.pg.query(`select ${q} as x`)).rows[0].x;
  await one("adm_setting_save('ai_on', 0)");
  assert.equal(await s.reserve(75), "ai_off"); assert.equal(await one(`ai_analysis_reserve('${U}')`), "ai_off");
  assert.equal(await s.reserve(75, FREE), "not_pro");
  assert.equal((await s.pg.query("select 1 from juango_ai_usage")).rows.length, 0);
  await one("adm_setting_save('ai_on', 1)"); assert.equal(await s.reserve(75), await s.day());
});
