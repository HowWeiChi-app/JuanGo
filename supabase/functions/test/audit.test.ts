// 可疑異動（14_異動紀錄.sql）：開發者從捲字 Adm 做的不通知，拿伺服器金鑰的照樣通知。設定方法見 store-sql.test.ts。
import { test } from "node:test";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

const path = process.env.PGLITE;
test("有暗號才算捲字 Adm；沒有、不對、還沒設定都照樣通知", { skip: path ? false : "沒設 PGLITE" }, async () => {
  const { PGlite } = await import(pathToFileURL(path!).href);
  const pg = new PGlite();
  await pg.exec(`
    create role anon; create role authenticated; create role service_role; create role supabase_auth_admin; create schema auth; create schema 管理;
    create table auth.users (id uuid primary key);
    create table juango_battle_players (user_id uuid primary key, name text, pid text);
    create table juango_battle_matches (id uuid primary key);
    create table juango_nickname_reports (id int primary key, status text);`);
  const all = readFileSync(new URL("../../14_異動紀錄.sql", import.meta.url), "utf8");
  const sql = all.slice(0, all.indexOf("create extension if not exists pg_net"));
  await pg.exec(sql); await pg.exec(sql);
  const as = async (role: string, headers: object, run: string) => {
    await pg.exec("begin");
    await pg.query("select set_config('request.jwt.claims', $1, true), set_config('request.headers', $2, true)", [JSON.stringify({ role }), JSON.stringify(headers)]);
    await pg.exec(run); await pg.exec("commit");
  };
  const last = async () => (await pg.query(`select a.via, 管理.audit_reason(a) why, v."身分" who from 管理.audit_log a, 管理.異動紀錄 v where v."時間" = a.at and v."哪一列" = a.row_key order by a.id desc limit 1`)).rows[0];
  const ok = { "x-adm-proof": "暗號" };
  await as("service_role", ok, "insert into juango_nickname_reports values (1, 'pending')");
  assert.deepEqual(await last(), { via: null, why: "用了伺服器金鑰", who: "伺服器金鑰" });   // 還沒設定雜湊
  await pg.query("insert into 管理.adm_proof (hash) values ($1)", [createHash("sha256").update("暗號").digest("hex")]);
  await as("service_role", ok, "insert into juango_nickname_reports values (2, 'pending')");
  assert.deepEqual(await last(), { via: "adm", why: null, who: "捲字 Adm" });
  await as("service_role", ok, "delete from juango_nickname_reports where id = 2");
  assert.deepEqual(await last(), { via: "adm", why: null, who: "捲字 Adm" });
  await as("service_role", { "x-adm-proof": "猜的" }, "insert into juango_nickname_reports values (3, 'pending')");
  assert.equal((await last() as any).why, "用了伺服器金鑰");
  await as("service_role", {}, "delete from juango_nickname_reports where id = 3");
  assert.equal((await last() as any).why, "用了伺服器金鑰");
  await as("anon", ok, "insert into juango_nickname_reports values (4, 'pending')");
  assert.equal((await last() as any).why, "沒登入卻改了資料");
  await pg.exec("update 管理.audit_alert_state set last_sent = null");
  const seen = async (r: string) => ((await pg.query(`select has_table_privilege('${r}', '管理.adm_proof', 'select') x`)).rows[0] as any).x;
  assert.deepEqual([await seen("anon"), await seen("authenticated"), await seen("service_role")], [false, false, false]);
  const got = ((await pg.query("select audit_alert_take() x")).rows[0] as any).x;
  assert.equal(got.rows.length, 4);   // 還沒設定的那次、猜錯、沒帶、沒登入
  // 一次動到超過 200 列，就算是後台也要講
  await pg.exec("update 管理.audit_alert_state set last_sent = null");
  await as("service_role", { ...ok, "x-forwarded-for": "1.1.1.1" }, "insert into juango_nickname_reports select g, 'x' from generate_series(100, 350) g");
  const big = ((await pg.query("select audit_alert_take() x")).rows[0] as any).x;
  assert.deepEqual([big.rows, big.bursts[0].n], [[], 251]);
});
