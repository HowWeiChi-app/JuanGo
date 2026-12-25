// 後台的版本和下載來源（60 的 juango_monitor_versions）。用 PGlite 跑，設定方法見 store-sql.test.ts。
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

const path = process.env.PGLITE, skip = path ? false : "沒設 PGLITE";
const uid = (n: number) => `00000000-0000-0000-0000-00000000000${n}`;

test("版本和下載來源：新舊 User-Agent 都讀得到，同一種手機以最近的為準", { skip }, async () => {
  const { PGlite } = await import(pathToFileURL(path!).href);
  const pg = new PGlite();
  const sql = readFileSync(new URL("../../60_後台資料瀏覽.sql", import.meta.url), "utf8");
  const from = sql.indexOf("create or replace function public.juango_monitor_versions()");
  assert.ok(from >= 0);
  await pg.exec(`
    create schema auth; create table auth.users (id uuid primary key, email text);
    create table auth.sessions (user_id uuid, user_agent text, refreshed_at timestamp, updated_at timestamptz, created_at timestamptz default now());
    create table juango_testflight (version text, build int, created_at timestamptz);
    create table juango_push_tokens (user_id uuid, platform text, version text, updated_at timestamptz);
    create table juango_user_backups (user_id uuid); create table juango_battle_players (user_id uuid);
    create function juango_user_label(u uuid) returns text language sql as $$ select u::text $$;
    ${sql.slice(from, sql.indexOf("$$;", sql.indexOf("$$", from) + 2) + 3)}
    insert into juango_testflight values ('1.0.0', 14, now() - interval '9 days'), ('1.1.0', 14, now());`);
  const people: [string, string][] = [   // User-Agent、幾分鐘前
    ["JuanGo/14 CFNetwork/3860.100.1 Darwin/25.0.0", "5"],                 // 舊版 iPhone：只有 build
    ["JuanGo/17 CFNetwork JuanGo-iOS/1.1.1 (17) appstore", "5"],
    ["JuanGo/17 CFNetwork JuanGo-iOS/1.1.1 (17) testflight", "5"],
    ["JuanGo Dev/17 CFNetwork JuanGo-iOS/1.1.1 (17) sideload", "5"],
    ["JuanGo-Android/1.1.0 (14)", "5"],                                    // 舊版 Android：沒有來源
    ["JuanGo-Android/1.1.1 (17) play", "5"],
    ["JuanGo-Android/1.1.1 (17) apk", "5"],
  ];
  for (const [i, [ua, ago]] of people.entries()) {
    await pg.query("insert into auth.users values ($1, $2)", [uid(i + 1), `u${i + 1}`]);
    await pg.query(`insert into auth.sessions (user_id, user_agent, updated_at) values ($1, $2, now() - interval '${ago} minutes')`, [uid(i + 1), ua]);
  }
  // u2 之前用 TestFlight；推播登記比較新，但沒有來源，不能把來源蓋成空的
  await pg.query(`insert into auth.sessions (user_id, user_agent, updated_at) values ($1, 'JuanGo/16 CFNetwork JuanGo-iOS/1.1.0 (16) testflight', now() - interval '1 day')`, [uid(2)]);
  await pg.query("insert into juango_push_tokens values ($1, 'ios', '1.1.1 (17)', now())", [uid(2)]);
  const rows = ((await pg.query("select juango_monitor_versions() x")).rows[0] as any).x.rows as any[];
  assert.deepEqual(rows.map((r) => [r.email, r.platform, r.version, r.source, r.dev]).sort(), [
    ["u1", "ios", "1.1.0 (14)", null, false],
    ["u2", "ios", "1.1.1 (17)", "appstore", false],
    ["u3", "ios", "1.1.1 (17)", "testflight", false],
    ["u4", "ios", "1.1.1 (17)", "sideload", true],
    ["u5", "android", "1.1.0 (14)", null, false],
    ["u6", "android", "1.1.1 (17)", "play", false],
    ["u7", "android", "1.1.1 (17)", "apk", false],
  ]);
});
