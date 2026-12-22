// 字庫戰爭停止服務（35、39）：2026-12-25 前照常開局，之後新局和進行中的局都擋下。SQL 用 PGlite 跑，設定方法見 store-sql.test.ts。
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

const path = process.env.PGLITE, skip = path ? false : "沒設 PGLITE";
const A = "00000000-0000-0000-0000-000000000001", END = "2026-12-25 00:00+08";
/** 把停服時間換成別的日期，測試不受今天幾號影響 */
const file = (f: string, end: string) => {
  const s = readFileSync(new URL(`../../${f}`, import.meta.url), "utf8");
  assert.equal(s.split(END).length, 2, `${f} 要剛好有一個停服時間`);
  return s.replace(END, end);
};

test("字庫戰爭：停服前能開局和接回，停服後都擋下", { skip }, async () => {
  const { PGlite } = await import(pathToFileURL(path!).href);
  const pg = new PGlite();
  await pg.exec(`
    create role anon; create role authenticated;
    create schema auth; create table auth.users (id uuid primary key);
    create function auth.uid() returns uuid language sql stable as $$ select '${A}'::uuid $$;
    create function has_pro(u uuid) returns boolean language sql as $$ select false $$;
    create table juango_battle_unlimited (user_id uuid, paused boolean);
    create table juango_wordwar_sync (user_id uuid primary key, season text not null default '', progress int not null default 0,
      run jsonb, run_at bigint not null default 0, platform text not null default '', updated_at timestamptz not null default now());
    insert into auth.users values ('${A}');`);
  const load = async (end: string) => { for (const f of ["35_字庫戰爭.sql", "39_字庫戰爭開局.sql"]) await pg.exec(file(f, end)); };
  const open = async () => (await pg.query<{ x: any }>(`select wordwar_open('2026-3', '{"a":1}', 5, 'ios') as x`)).rows[0].x;
  await load("2099-01-01 00:00+08");
  assert.deepEqual([(await open()).resumed, (await open()).resumed], [false, true]);
  await load("2020-01-01 00:00+08");
  await assert.rejects(open(), /已停止服務/);                                  // 進行中的局也接不回來
  await assert.rejects(pg.query("select wordwar_start()"), /已停止服務/);
});
