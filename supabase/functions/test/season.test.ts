// 賽季的起訖（07_排位賽.sql）：2026 每季兩個月，2027 起三個月。SQL 用 PGlite 跑，設定方法見 store-sql.test.ts。
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

const path = process.env.PGLITE, skip = path ? false : "沒設 PGLITE";

test("賽季起訖：2026 兩個月、2027 起三個月，前一季接得上", { skip }, async () => {
  const { PGlite } = await import(pathToFileURL(path!).href);
  const pg = new PGlite();
  const sql = readFileSync(new URL("../../07_排位賽.sql", import.meta.url), "utf8").replace(/\r/g, "");
  await pg.exec("create function battle_local(t timestamptz) returns timestamp language sql stable as $$ select t at time zone 'Asia/Taipei' $$;");
  for (const f of ["battle_season", "battle_season_first", "battle_season_last", "battle_season_prev"]) {
    await pg.exec(sql.match(new RegExp(`create or replace function public\\.${f}\\([\\s\\S]*?\\n\\$\\$;`))![0]);
  }
  const at = async (t: string) => Object.values((await pg.query(
    "with s as (select battle_season($1::timestamptz) s) select s, battle_season_first(s)::text f, battle_season_last(s)::text l, battle_season_prev(s) p from s", [t])).rows[0] as any);
  assert.deepEqual(await at("2026-12-31T23:59:00+08:00"), ["2026-S6", "2026-11-01", "2026-12-31", "2026-S5"]);
  assert.deepEqual(await at("2027-01-01T00:00:00+08:00"), ["2027-S1", "2027-01-01", "2027-03-31", "2026-S6"]);
  assert.deepEqual(await at("2027-04-01T00:00:00+08:00"), ["2027-S2", "2027-04-01", "2027-06-30", "2027-S1"]);
  assert.deepEqual(await at("2027-12-31T23:59:00+08:00"), ["2027-S4", "2027-10-01", "2027-12-31", "2027-S3"]);
});
