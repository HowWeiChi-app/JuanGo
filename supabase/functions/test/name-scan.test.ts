// AI 名稱掃描（55）。SQL 用 PGlite 跑，設定方法見 store-sql.test.ts。
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { type Found, report, run } from "../name-scan/handler.ts";
import type { Db } from "../_shared/db.ts";

const path = process.env.PGLITE, skip = path ? false : "沒設 PGLITE";
const file = (f: string) => readFileSync(new URL(`../../${f}`, import.meta.url), "utf8").replace(/^create extension.*$/gm, "");
const uid = (n: number) => `00000000-0000-0000-0000-00000000000${n}`;
const env = (k: string) => ({ ANTHROPIC_API_KEY: "k", ALERT_EMAIL: "dev@example.com" } as Record<string, string>)[k];

type Sent = { names: { n: number; name: string }[]; raw: string };
/** 假的 AI：answer 決定每個名稱的結果，回 null 就是漏答 */
const ai = (answer: (name: string) => string | null, status = 200) => {
  const sent: Sent[] = [];
  const http = (async (_: string, init: RequestInit) => {
    const raw = String(init.body), names = JSON.parse(JSON.parse(raw).messages[0].content) as Sent["names"];
    sent.push({ names, raw });
    const results = names.flatMap((x) => { const verdict = answer(x.name); return verdict ? [{ n: x.n, verdict, reason: verdict === "ok" ? "" : "原因" }] : []; });
    return new Response(JSON.stringify({ stop_reason: "end_turn", content: [{ type: "text", text: JSON.stringify({ results }) }] }), { status });
  }) as unknown as typeof fetch;
  return { http, sent };
};
const box = () => { const mails: { to: string; text: string }[] = []; return { mails, mail: async (m: { to: string; text: string }) => { mails.push(m); } }; };

async function setup() {
  const { PGlite } = await import(pathToFileURL(path!).href);
  const pg = new PGlite();
  await pg.exec(`
    create role anon; create role authenticated; create role service_role;
    create schema cron; create table cron.job (jobname text, schedule text);
    create function cron.unschedule(n text) returns boolean language sql as $$ delete from cron.job where jobname = n; select true $$;
    create function cron.schedule(n text, s text, c text) returns bigint language sql as $$ insert into cron.job values (n, s); select 1::bigint $$;
    create table juango_battle_players (user_id uuid primary key, name text, name_locked boolean default false);
    create table juango_battle_locked_names (name text primary key); create table juango_battle_bot_removed (name text primary key);
    create table juango_nickname_reports (id bigserial, reporter uuid, target uuid, nickname text, reason text, status text default 'pending', created_at timestamptz default now());
    create table juango_shared_lists (name text, expires_at timestamptz);
    create table juango_groups (name text); create table juango_group_lists (name text);
    create table juango_book_submissions (publisher text, book text, lesson text, status text, note text, reviewed_at timestamptz, replaces bigint);
    insert into juango_battle_players values ('${uid(1)}', '壞名字'), ('${uid(2)}', '壞名字'), ('${uid(3)}', '怪名字'), ('${uid(4)}', '王小明'), ('${uid(5)}', '玩家012345');
    insert into juango_shared_lists values ('壞清單', now() + interval '1 hour'), ('過期清單', now() - interval '1 hour');
    insert into juango_groups values ('王小明');
    insert into juango_book_submissions values ('', '課本', 'L1', 'pending'), ('退回', '退回', '退回', 'rejected');`);
  const s = file("05_對戰基礎.sql"), i = s.indexOf("create or replace function public.battle_new_name()");
  await pg.exec(s.slice(i, s.indexOf("$$;", i) + 3));
  await pg.exec(file("55_名稱掃描.sql")); await pg.exec(file("55_名稱掃描.sql"));   // 可重跑
  await pg.exec(file("68_後台設定.sql"));
  const rows = async (q: string, a: unknown[] = []) => (await pg.query(q, a)).rows as any[];
  const db = {
    rpc: async (fn: string, args: Record<string, unknown> = {}) => {
      const k = Object.keys(args);
      try {
        const [r] = await rows(`select ${fn}(${k.map((x, n) => `${x} => $${n + 1}`).join(", ")}) as x`, k.map((x) => typeof args[x] === "object" ? JSON.stringify(args[x]) : args[x]));
        return { data: r.x, error: null };
      } catch (e) { return { data: null, error: { message: String(e) } }; }
    },
  } as unknown as Db;
  const later = () => pg.exec("update juango_name_scan set started_at = now() - interval '11 minutes'");
  return { pg, rows, db, later };
}
const judge = (n: string) => n.startsWith("壞") ? "bad" : n.startsWith("怪") ? "unsure" : "ok";

test("掃描：不雅的玩家名稱換成玩家＋6 位數，其他只列出來；看過的不再送", { skip }, async () => {
  const { rows, db, later } = await setup();
  const a = ai(judge), b = box();
  const res = await run(db, env, b.mail, a.http);
  assert.deepEqual([res.status, await res.text()], [200, "checked 6, found 3"]);
  // 系統給的名稱、過期的分享、退回的投稿不送；同樣的文字只送一次；不帶帳號
  assert.deepEqual(a.sent[0].names.map((x) => x.name).sort(), ["L1", "壞名字", "壞清單", "怪名字", "王小明", "課本"].sort());
  assert.ok(!a.sent[0].raw.includes("00000000-"));
  const names = (await rows("select name from juango_battle_players order by user_id")).map((r) => r.name);
  assert.match(names[0], /^玩家\d{6}$/); assert.match(names[1], /^玩家\d{6}$/);
  assert.notEqual(names[0], names[1]);
  assert.deepEqual(names.slice(2), ["怪名字", "王小明", "玩家012345"]);
  assert.deepEqual(await rows("select name from juango_battle_locked_names"), [{ name: "壞名字" }]);
  assert.equal((await rows("select count(*)::int n from juango_battle_players where name_locked"))[0].n, 0);   // 可以自己再改
  assert.equal((await rows("select name from juango_shared_lists where name = '壞清單'")).length, 1);
  assert.equal(b.mails.length, 1);
  assert.equal(b.mails[0].to, "dev@example.com");
  assert.match(b.mails[0].text, /不雅｜玩家名稱「壞名字」：原因（已換成玩家＋6 位數，2 位）/);
  assert.match(b.mails[0].text, /不確定｜玩家名稱「怪名字」：原因（未處理）/);
  assert.equal((await run(db, env, b.mail, a.http)).status, 429);   // 10 分鐘內不重做
  await later();
  assert.equal(await (await run(db, env, b.mail, a.http)).text(), "checked 0, found 0");
  assert.deepEqual([a.sent.length, b.mails.length], [1, 1]);
  assert.deepEqual(await rows("select * from cron.job"), [{ jobname: "name-scan", schedule: "0 8,20 * * *" }]);
});

test("人工處理：換掉不確定的、放行誤判的", { skip }, async () => {
  const { rows, db } = await setup();
  await run(db, env, box().mail, ai(judge).http);
  assert.equal((await rows(`select count(*)::int n from 管理.名稱掃描`))[0].n, 3);
  assert.equal((await rows(`select 管理.換掉玩家名稱('怪名字') x`))[0].x, "已換掉 1 位玩家的名稱");
  assert.equal((await rows(`select 管理.換掉玩家名稱('沒這個人') x`))[0].x, "沒有玩家使用這個名稱");
  await rows(`select 管理.名稱沒問題('壞名字')`);
  assert.deepEqual(await rows("select name from juango_battle_locked_names"), [{ name: "怪名字" }]);
  assert.deepEqual((await rows(`select "名稱" n from 管理.名稱掃描 order by 1`)).map((r) => r.n), ["壞清單", "怪名字"].sort());
});

test("AI 失敗或漏答：不記，下次再問；問的時候已經改名就不動", { skip }, async () => {
  const { pg, rows, db, later } = await setup();
  const b = box();
  assert.equal((await run(db, env, b.mail, ai(judge, 500).http)).status, 502);
  assert.equal((await rows("select * from juango_name_checks")).length, 0);
  await later();
  await run(db, env, b.mail, ai((n) => n === "課本" ? null : judge(n)).http);
  assert.deepEqual(await db.rpc("name_scan_take", { p_limit: 9 }), { data: ["課本"], error: null });
  const mails = b.mails.length;
  await pg.exec(`update juango_battle_players set name = '壞二' where user_id = '${uid(4)}'`);
  await later();
  const slow = ai(judge), http = (async (u: string, i: RequestInit) => {
    await pg.exec(`update juango_battle_players set name = '好名字' where user_id = '${uid(4)}'`);
    return slow.http(u, i);
  }) as unknown as typeof fetch;
  assert.equal(await (await run(db, env, b.mail, http)).text(), "checked 2, found 0");
  assert.equal((await rows(`select name from juango_battle_players where user_id = '${uid(4)}'`))[0].name, "好名字");
  assert.equal(b.mails.length, mails);
});

test("App 的角色叫不動掃描函式，也讀不到結果", { skip }, async () => {
  const { pg } = await setup();
  for (const role of ["anon", "authenticated"]) {
    for (const q of ["select name_scan_start()", "select name_scan_take(1)", "select name_scan_save('[]')", "select name_scan_rename('x')", "select * from juango_name_checks", "select * from 管理.名稱掃描"]) {
      await assert.rejects(pg.exec(`set role ${role}; ${q}`), /permission denied/, `${role} ${q}`);
      await pg.exec("reset role");
    }
  }
  await pg.exec("set role service_role; select name_scan_take(1); reset role");
});

test("缺金鑰就不開始；信裡的名稱會跳脫", async () => {
  const none = { rpc: async () => { throw new Error("不該叫到資料庫"); } } as unknown as Db;
  assert.equal((await run(none, () => undefined, box().mail)).status, 500);
  assert.equal((await run(none, env, null)).status, 500);
  const f: Found = { text: "<img src=x>", kind: "群組", verdict: "unsure", reason: "", renamed: 0 };
  assert.ok(report([f]).html.includes("&lt;img src=x&gt;") && !report([f]).html.includes("<img"));
});

test("後台關掉名稱掃描就不掃；讀不到設定也不掃", { skip }, async () => {
  const { db, rows } = await setup(), b = box();
  let asked = 0;
  const http = (async () => { asked++; return new Response("{}"); }) as unknown as typeof fetch;
  await rows("select adm_setting_save('name_scan', 0)");
  assert.equal(await (await run(db, env, b.mail, http)).text(), "off");
  await rows("drop function adm_settings()");
  assert.equal((await run(db, env, b.mail, http)).status, 502);
  assert.equal(asked, 0);
});
