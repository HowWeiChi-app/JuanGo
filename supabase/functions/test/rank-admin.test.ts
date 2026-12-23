// 排位管理（62_排位管理.sql）：改名次數、封／解封、只通知本人、用過的名稱。用 PGlite 跑，設定方法見 store-sql.test.ts。
import { test } from "node:test";
import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { handle } from "../beta-admin/handler.ts";
import type { Db } from "../_shared/db.ts";

const path = process.env.PGLITE, skip = path ? false : "沒設 PGLITE";
const root = new URL("../../", import.meta.url);
const file = (n: string) => readFileSync(new URL(readdirSync(root).find((f) => f.startsWith(n) && f.endsWith(".sql"))!, root), "utf8").replace(/^create extension.*$/gm, "");
const A = "00000000-0000-0000-0000-00000000000a", B = "00000000-0000-0000-0000-00000000000b";

async function setup() {
  const { PGlite } = await import(pathToFileURL(path!).href);
  const pg = new PGlite();
  await pg.exec(`
    create role anon; create role authenticated; create role service_role; create schema auth;
    create table auth.users (id uuid primary key);
    create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
    create schema cron; create table cron.job (jobid bigint, jobname text, schedule text, command text);
    create function cron.unschedule(n text) returns boolean language sql as $$ select true $$;
    create function cron.unschedule(n bigint) returns boolean language sql as $$ select true $$;
    create function cron.schedule(n text, s text, c text) returns bigint language sql as $$ select 1::bigint $$;
    create schema 管理; create table public.juango_dev_testers (user_id uuid);
    create function 管理.audit() returns trigger language plpgsql as $$ begin return coalesce(new, old); end $$;
    insert into auth.users values ('${A}'), ('${B}');`);
  for (const n of ["05_", "07_", "15_", "41_", "46_", "62_"]) await pg.exec(file(n));
  await pg.exec(file("62_"));   // 可重跑
  const one = async (q: string, p: unknown[] = []) => ((await pg.query(q, p)).rows[0] as any)?.x;
  const as = async (uid: string) => { await pg.query("select set_config('test.uid', $1, false)", [uid]); };
  const rename = (name: string) => one("select battle_set_name($1, 3) x", [name]);
  const me = () => one("select battle_me(3) x");
  return { pg, one, as, rename, me };
}

test("改名一週 3 次：沒改到和改失敗不算，下週重算；舊名稱記下來", { skip }, async () => {
  const { pg, one, as, rename, me } = await setup();
  await as(A);
  const first = (await me()).name;
  await rename("甲一"); await rename("甲一");                       // 同名不算
  await assert.rejects(rename("x"), /2 到 12/);                     // 失敗不算
  await rename("甲二"); await rename("甲三");
  await assert.rejects(rename("甲四"), /一週最多改名 3 次/);
  await pg.query("update juango_battle_players set name_week = name_week - 7 where user_id = $1", [A]);
  await rename("甲一");                                             // 下週可以，改回舊名也行
  assert.equal(await one("select name_changes x from juango_battle_players where user_id = $1", [A]), 1);
  const used = (await pg.query("select name from juango_battle_name_history where user_id = $1", [A])).rows.map((r: any) => r.name).sort();
  assert.deepEqual(used, [first, "甲一", "甲二", "甲三"].sort());
});

test("後台封排位：原因看得到、配不到、只通知本人；解封後舊的外掛紀錄不算", { skip }, async () => {
  const { pg, one, as, me } = await setup();
  await as(B); await me();
  await as(A); const pid = (await me()).pid;
  await pg.query("insert into juango_push_tokens (token, platform, bundle, user_id) values ($1, 'ios', 'me.howweichi.juango', $2), ($3, 'ios', 'me.howweichi.juango', $4), ($5, 'ios', 'me.howweichi.juango', null)",
    ["a".repeat(64), A, "b".repeat(64), B, "c".repeat(64)]);

  assert.equal(await one("select admin_rank_lock('zzzz', true) x"), "not_found");
  assert.equal(await one("select admin_rank_lock($1, true, ' 惡意拖延。 ') x", [String(pid).toUpperCase()]), "ok");
  assert.equal((await me()).ranked_lock, "惡意拖延。如有疑問請聯絡開發者");
  assert.ok((await me()).ranked_locked_at);
  await assert.rejects(one("select battle_find(3) x"), /排位賽暫停中：惡意拖延/);

  const notice = await one("select id x from juango_announcements where target_user = $1", [A]);
  const phones = (await pg.query("select token from juango_announce_tokens($1, 'all', 0, 200)", [notice])).rows.map((r: any) => r.token);
  assert.deepEqual(phones, ["a".repeat(64)]);                       // 別人和沒登入的手機收不到

  await one("select admin_rank_lock($1, false) x", [pid]);
  assert.equal((await me()).ranked_lock, null);
  assert.equal(await one("select count(*)::int x from juango_announcements where target_user = $1", [A]), 0);   // 還沒送的收回

  // 解除前有 2 筆外掛紀錄，解除後再 1 筆不該馬上又封
  await pg.query("insert into juango_battle_bot_flags (user_id, quick, avg_ms, at) values ($1, 9, 900, now() - interval '1 day'), ($1, 9, 900, now() - interval '1 day')", [A]);
  await pg.query("select battle_flag_bot($1, null, 9, 900)", [A]);
  assert.equal((await me()).ranked_lock, null);
  await pg.query("select battle_flag_bot($1, null, 9, 900)", [A]); await pg.query("select battle_flag_bot($1, null, 9, 900)", [A]);
  assert.match((await me()).ranked_lock, /系統偵測到疑似外掛/);      // 解除後又滿 3 次照樣封
  assert.equal(await one("select count(*)::int x from juango_announcements where target_user = $1", [A]), 1);
});

test("後台的 rank_lock 動作：封、解封、查無此人、缺參數", { skip }, async () => {
  const { pg, as, me } = await setup();
  await as(A); const pid = String((await me()).pid).toUpperCase();   // 後台顯示的是大寫
  const db = { async rpc(fn: string, a: Record<string, unknown> = {}) {
    if (fn === "beta_rate_hit") return { data: true, error: null };
    const names = Object.keys(a);
    try {
      const r = await pg.query(`select ${fn}(${names.map((n, i) => `${n} => $${i + 1}`).join(", ")}) x`, Object.values(a));
      return { data: (r.rows[0] as any).x, error: null };
    } catch (e) { return { data: null, error: { message: String(e) } }; }
  } } as unknown as Db;
  const KEY = "test-admin-key-0123456789";
  const env = (k: string) => k === "BETA_ADMIN_KEY" ? KEY : undefined;
  const act = async (b: Record<string, unknown>, key = KEY) => (await handle(new Request("http://x", {
    method: "POST", headers: { "content-type": "application/json", "x-admin-key": key }, body: JSON.stringify(b),
  }), db, env, null)).json() as Promise<Record<string, any>>;

  assert.equal((await act({ action: "rank_lock", pid, locked: true }, "wrong-key-wrong-key")).error, "unauthorized");
  assert.equal((await act({ action: "rank_lock", pid })).error, "invalid");
  assert.equal((await act({ action: "rank_lock", pid: "a b'", locked: true })).error, "invalid");
  assert.equal((await act({ action: "rank_lock", pid: "zzzz", locked: true })).error, "not_found");
  assert.equal((await act({ action: "rank_lock", pid, locked: true, reason: "  " })).ok, true);
  assert.equal((await me()).ranked_lock, "開發者暫停了您的排位賽。如有疑問請聯絡開發者");
  assert.equal((await act({ action: "rank_lock", pid, locked: false })).ok, true);
  assert.equal((await me()).ranked_lock, null);
});
