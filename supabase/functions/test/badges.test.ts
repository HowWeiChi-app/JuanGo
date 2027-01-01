// 活動徽章（supabase/59_活動徽章.sql）：node --test supabase/functions/test/，SQL 用 PGlite 跑（見 store-sql.test.ts）
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { handle as admin } from "../beta-admin/handler.ts";
import { goodPath, parseEvent } from "../beta-admin/events.ts";
import type { Db } from "../_shared/db.ts";

const lib = process.env.PGLITE;
const read = (f: string) => readFileSync(new URL(`../../${f}`, import.meta.url), "utf8");
const id = (n: number) => `00000000-0000-0000-0000-${String(n).padStart(12, "0")}`;

const XMAS = { title: "2026 聖誕節", note: "2026 年曾練習或參加單字對戰", back: "2026", look: 3, color: "#23694C", art: [["#FFF6E6", "", 0, "M1 1L2 2Z"]],
  party: { title: "聖誕快樂", sub: "送您一枚徽章", confetti: ["#E5485D", "#3FA36B"], enter: "pop", turns: 1 }, form: { pic: "tree" },
  need: "any", times: 1, from_at: "2025-12-31T16:00:00Z", to_at: "2026-12-31T16:00:00Z" };

async function open() {
  const { PGlite } = await import(pathToFileURL(lib!).href);
  const db = new PGlite();
  await db.exec(`create role anon; create role authenticated; create role service_role; create schema auth;
    create table auth.users (id uuid primary key);
    create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
    grant usage on schema auth to anon, authenticated;
    create table juango_dev_testers (user_id uuid primary key);
    create table juango_user_backups (user_id uuid primary key references auth.users on delete cascade, data jsonb);
    create table juango_battle_matches (id uuid primary key default gen_random_uuid(), status text, reason text, p1 uuid, p2 uuid,
      p1_score int not null default 0, p2_score int not null default 0, created_at timestamptz not null default '2026-12-01');
    create table juango_battle_rounds (match_id uuid, n int, p1_pick smallint, p2_pick smallint);`);
  for (let i = 1; i <= 30; i++) await db.query("insert into auth.users values ($1)", [id(i)]);
  await db.query("insert into juango_dev_testers values ($1)", [id(30)]);
  const sql = read("59_活動徽章.sql");
  await db.exec(sql);
  await db.exec(sql);   // 可以重跑
  const as = async (role: string, u: number | null, q: string) => {
    await db.exec(`select set_config('test.uid', '${u === null ? "" : id(u)}', false); set role ${role}`);
    try { return (await db.query(q)).rows as any[]; } finally { await db.exec("reset role"); }
  };
  const admin = async (q: string, args: unknown[] = []) => {
    await db.exec("set role service_role");
    try { return (await db.query(`select ${q} v`, args)).rows[0].v; } finally { await db.exec("reset role"); }
  };
  return {
    db, as, admin,
    /** 看得到的全部；mine 只留拿到的 */
    seen: async (u: number | null) => (await as(u === null ? "anon" : "authenticated", u, "select my_badges() b"))[0].b as any[],
    async mine(u: number | null) { return (await this.seen(u)).filter((b) => b.earned); },
    backup: (u: number, data: unknown) =>
      db.query("insert into juango_user_backups values ($1, $2) on conflict (user_id) do update set data = excluded.data", [id(u), JSON.stringify(data)]),
    log: (...dates: unknown[]) => ({ logs: dates.map((date) => ({ term: "a", date, result: 2, wasNew: false })) }),
    match: async (p1: number, p2: number | null, status: string, reason: string | null, s1 = 0, s2 = 0, at = "2026-12-01") =>
      (await db.query("insert into juango_battle_matches (p1, p2, status, reason, p1_score, p2_score, created_at) values ($1,$2,$3,$4,$5,$6,$7) returning id",
        [id(p1), p2 && id(p2), status, reason, s1, s2, at])).rows[0].id,
    save: (e: object, n: number | null = null) => admin("admin_badge_save($1, $2)", [n, JSON.stringify(e)]),
    /** 存草稿 → 發給自己 → 手機看過 → 發給所有人 */
    async launch(e: object, at: string | null = null) {
      const n = await this.save(e);
      assert.equal(await admin("admin_badge_test($1)", [n]), "ok");
      await this.mine(30);
      assert.equal(await admin("admin_badge_release($1, $2)", [n, at]), "ok");
      return n;
    },
  };
}
const skip = { skip: !lib && "PGLITE 沒設" };

test("聖誕節活動：2026 年練習過或打過對戰就有", skip, async () => {
  const t = await open();
  await t.backup(1, t.log("2026-11-20T10:00:00Z"));
  const n = await t.launch(XMAS);
  const has = async (u: number) => (await t.mine(u)).length === 1;
  const count = async () => (await t.db.query("select count(*)::int n from juango_badge_awards")).rows[0].n;
  assert.equal(await count(), 1, "發出去時就先記下已經符合的人");
  assert.equal(await t.admin("admin_badge_count($1)", [n]), 1);
  const [b] = await t.mine(1);
  assert.deepEqual(b, { id: `event-${n}`, title: XMAS.title, note: XMAS.note, back: "2026", look: 3, color: XMAS.color, art: XMAS.art, party: { ...XMAS.party, rev: "live" }, earned: true, ended: Date.now() >= Date.parse(XMAS.to_at) });
  await t.mine(1);
  assert.equal(await count(), 1, "重複呼叫不會重複記");

  // 沒練習、只有單字、壞掉的資料：不給，也不能出錯
  assert.equal(await has(2), false);
  for (const d of [{}, { logs: null }, { logs: "x" }, { logs: {} }, { logs: [1, null, "2026", []] }, t.log(null), t.log(20261225), t.log("2026-99"), t.log("2026-13-45T99:99:99Z"), t.log("壞掉")]) {
    await t.backup(2, d);
    assert.equal(await has(2), false, JSON.stringify(d));
  }
  await t.backup(2, { logs: [{ date: "壞掉" }, null, { date: "2026-02-31T10:00:00Z" }, { date: "2026-12-25T00:00:00Z" }] });
  assert.equal(await has(2), true, "壞掉的那筆不影響正常的");

  // 年份照台灣時間；活動結束後才同步的也算
  for (const [u, date, ok] of [[3, "2025-12-31T15:59:59Z", false], [4, "2025-12-31T16:00:00Z", true], [5, "2026-12-31T15:59:59Z", true], [6, "2026-12-31T16:00:00Z", false]] as const) {
    await t.backup(u, t.log(date));
    assert.equal(await has(u), ok, date);
  }

  // 對戰：打完的兩邊都有；和機器人打也算；沒作答的、等人的不算；中途離開只算有作答的那邊
  await t.match(7, 8, "finished", "score", 500, 0);
  await t.match(9, null, "finished", "score", 0);
  await t.match(10, 11, "finished", "abandoned");
  await t.match(12, null, "waiting", null);
  await t.match(13, 14, "finished", "left", 300, 0);
  const wrong = await t.match(15, 16, "finished", "left");
  await t.db.query("insert into juango_battle_rounds values ($1, 1, null, 2)", [wrong]);
  await t.match(17, 18, "finished", "score", 9, 9, "2026-12-31T16:00:00Z");
  for (const [u, ok] of [[7, true], [8, true], [9, true], [10, false], [11, false], [12, false], [13, true], [14, false], [15, false], [16, true], [17, false], [18, false]] as const)
    assert.equal(await has(u), ok, `對戰 ${u}`);

  // 紀錄之後不見了，徽章還在；刪帳號就一起刪
  await t.db.query("delete from juango_user_backups where user_id = $1", [id(1)]);
  assert.equal(await has(1), true);
  const before = await count();
  await t.db.query("delete from auth.users where id = $1", [id(2)]);
  assert.equal(await count(), before - 1);

  // 停止後新的人拿不到，拿過的還在；繼續發就又拿得到
  assert.equal(await t.admin("admin_badge_stop($1)", [n]), "ok");
  await t.backup(19, t.log("2026-12-01T10:00:00Z"));
  assert.equal(await has(19), false);
  assert.equal(await has(4), true);
  assert.equal(await t.admin("admin_badge_delete($1)", [n]), "state", "發過的不能刪");
  assert.equal(await t.admin("admin_badge_resume($1)", [n]), "ok");
  assert.equal(await has(19), true);
});

test("先發給自己，看過才能發給所有人；預約時間前拿不到", skip, async () => {
  const t = await open();
  await t.backup(1, t.log("2026-11-20T10:00:00Z"));
  const n = await t.save(XMAS), step = async () => (await t.admin("admin_badge_list()"))[0].step;
  assert.equal(await step(), "draft");
  assert.deepEqual(await t.mine(30), [], "沒按之前自己也看不到");
  assert.equal(await t.admin("admin_badge_release($1)", [n]), "unseen");
  await t.admin("admin_badge_test($1)", [n]);
  assert.equal(await step(), "sent");
  assert.deepEqual(await t.mine(1), [], "一般人看不到草稿");
  assert.equal(await t.admin("admin_badge_release($1)", [n]), "unseen", "手機還沒看過");
  assert.equal((await t.mine(30))[0].party.rev, "test1", "不符合條件的開發帳號也看得到");
  assert.equal(await step(), "seen");
  await t.admin("admin_badge_test($1)", [n]);
  assert.equal((await t.mine(30))[0].party.rev, "test2", "再發一次動畫會重播");
  // 改過就要重看
  assert.equal(await t.save({ ...XMAS, title: "耶誕" }, n), n);
  assert.equal(await step(), "draft");
  await t.admin("admin_badge_test($1)", [n]);
  await t.mine(30);

  assert.equal(await t.admin("admin_badge_release($1, now() + interval '1 day')", [n]), "ok");
  assert.equal(await step(), "scheduled");
  assert.deepEqual(await t.mine(1), []);
  assert.deepEqual(await t.mine(30), [], "預約後自己也要等");
  await t.db.exec("update juango_badge_events set opens_at = now() - interval '1 minute'");
  assert.equal((await t.mine(1))[0].title, "耶誕");
  assert.deepEqual(await t.mine(30), [], "開發帳號沒練習過就沒有");

  // 發出去之後只改得動外觀和文字
  await t.save({ ...XMAS, title: "聖誕", need: "login", times: 99 }, n);
  const [e] = await t.admin("admin_badge_list()");
  assert.deepEqual([e.title, e.need, e.times, e.step, e.awarded], ["聖誕", "any", 1, "live", 1]);

  // 開發者選項的活動徽章頁：所有狀態都列出來，草稿看到就算看過；一般人拿到空的
  const d = await t.save({ ...XMAS, title: "草稿" }), dev = async (u: number) => (await t.as("authenticated", u, "select dev_badges() b"))[0].b as any[];
  assert.deepEqual(await dev(1), []);
  assert.equal((await t.admin("admin_badge_list()"))[0].step, "draft", "一般人開不算看過");
  assert.deepEqual((await dev(30)).map((b) => [b.title, b.step]), [["草稿", "seen"], ["聖誕", "live"]]);
  assert.deepEqual((await dev(30))[1].party.sub, XMAS.party.sub);
  assert.deepEqual(await t.mine(30), [], "沒按「先發給自己」就不會自己跳出來");
  assert.equal(await t.admin("admin_badge_delete($1)", [d]), "ok");

  // 還沒到預約時間就取消：退回草稿，先記下的人也清掉
  const m = await t.launch({ ...XMAS, party: null }, "2099-01-01");
  assert.equal(await t.admin("admin_badge_stop($1)", [m]), "ok");
  assert.equal((await t.db.query("select count(*)::int n from juango_badge_awards where event_id = $1", [m])).rows[0].n, 0);
  assert.equal(await t.admin("admin_badge_delete($1)", [m]), "ok");
});

test("活動開跑後，沒拿到的人（沒登入也是）看得到灰色圖示；結束後還在；沒開始、停止的看不到", skip, async () => {
  const t = await open(), E = { ...XMAS, from_at: "2020-01-01", to_at: "2099-01-01", need: "practice" };
  const all = async (u: number | null) => (await t.seen(u)).map((b) => [b.title, b.earned]);
  await t.backup(1, t.log("2026-05-01T10:00:00Z"));
  const n = await t.save(E);
  await t.admin("admin_badge_test($1)", [n]); await t.mine(30);
  assert.deepEqual([await all(null), await all(2)], [[], []], "草稿");
  await t.admin("admin_badge_release($1, $2)", [n, new Date(Date.now() + 86_400_000).toISOString()]);
  assert.deepEqual([await all(null), await all(1)], [[], []], "預約中");
  await t.db.query("update juango_badge_events set opens_at = now() - interval '1 minute' where id = $1", [n]);
  assert.deepEqual([await all(null), await all(2), await all(1)], [[["2026 聖誕節", false]], [["2026 聖誕節", false]], [["2026 聖誕節", true]]]);
  assert.equal((await t.db.query("select count(*)::int n from juango_badge_awards")).rows[0].n, 1, "只是看得到，不算拿到");
  await t.db.query("update juango_badge_events set from_at = now() + interval '1 day' where id = $1", [n]);
  assert.deepEqual(await all(null), [], "發了但活動期間還沒開始");
  await t.db.query("update juango_badge_events set from_at = '2020-01-01', to_at = now() - interval '1 minute' where id = $1", [n]);
  assert.deepEqual([await all(null), await all(2), await all(1)], [[["2026 聖誕節", false]], [["2026 聖誕節", false]], [["2026 聖誕節", true]]], "結束後圖示還在");
  assert.deepEqual((await t.seen(2)).map((b) => b.ended), [true]);
  await t.db.query("update juango_badge_events set to_at = '2099-01-01' where id = $1", [n]);
  await t.admin("admin_badge_stop($1)", [n]);
  assert.deepEqual([await all(null), await all(1)], [[], [["2026 聖誕節", true]]], "停止");
});

test("慶祝動畫播過就記在帳號上，重裝或換手機不會再播", skip, async () => {
  const t = await open(), played = (u: number, id: string) => t.as("authenticated", u, `select badge_played('${id}')`);
  await t.backup(1, t.log("2026-05-01T10:00:00Z")); await t.backup(2, t.log("2026-05-01T10:00:00Z"));
  const n = await t.launch(XMAS), party = async (u: number) => (await t.mine(u))[0].party;
  assert.ok(await party(1)); assert.ok(await party(2));
  await played(1, "event-999"); await played(1, "x"); await played(3, `event-${n}`);
  assert.ok(await party(1));
  await played(1, `event-${n}`); await played(1, `event-${n}`);
  assert.equal(await party(1), null);
  assert.ok(await party(2), "別人的不受影響");
  await assert.rejects(t.as("anon", null, `select badge_played('event-${n}')`), /permission denied/);
});

test("各種條件和次數；兩個活動各算各的", skip, async () => {
  const t = await open();
  // 台灣同一天的早上和晚上（UTC 是兩天）只算一天
  await t.backup(1, t.log("2026-12-01T22:00:00Z", "2026-12-02T12:00:00Z"));
  await t.backup(2, t.log("2026-12-01T10:00:00Z", "2026-12-01T22:00:00Z"));
  await t.match(3, 1, "finished", "score");
  await t.match(3, null, "finished", "score");
  const days = await t.launch({ ...XMAS, title: "兩天", need: "practice", times: 2 });
  const fights = await t.launch({ ...XMAS, title: "兩場", need: "battle", times: 2 });
  const both = await t.launch({ ...XMAS, title: "加起來", need: "any", times: 2, party: null });
  const login = await t.launch({ ...XMAS, title: "登入", need: "login", from_at: "2020-01-01", to_at: "2099-01-01" });
  const old = await t.launch({ ...XMAS, title: "過期", need: "login", from_at: "2020-01-01", to_at: "2099-01-01" });
  await t.db.query("update juango_badge_events set to_at = '2020-02-01' where id = $1", [old]);
  const got = async (u: number) => (await t.mine(u)).map((b) => b.title).sort();
  assert.deepEqual(await got(1), ["加起來", "登入"].sort());
  assert.deepEqual(await got(2), ["兩天", "加起來", "登入"].sort());
  assert.deepEqual(await got(3), ["兩場", "加起來", "登入"].sort());
  assert.deepEqual(await got(4), ["登入"]);
  assert.equal((await t.mine(3)).find((b) => b.title === "加起來").party, null, "不播慶祝畫面");
  assert.ok(days && fights && both && login);
});

test("App 不能自己寫、自己查別人的，沒登入不能呼叫", skip, async () => {
  const t = await open();
  const n = await t.save(XMAS);
  for (const role of ["anon", "authenticated"])
    for (const q of [`insert into juango_badge_awards values (auth.uid(), ${n})`, "select * from juango_badge_awards", "select * from juango_badge_events",
      `select * from badge_event_users(${n})`, "select admin_badge_list()", `select admin_badge_save(null, '{}')`, `select admin_badge_test(${n})`, `select admin_badge_release(${n})`,
      `select admin_badge_stop(${n})`, `select admin_badge_resume(${n})`, `select admin_badge_delete(${n})`, `select admin_badge_count(${n})`])
      await assert.rejects(t.as(role, 1, q), /permission denied/, `${role}: ${q}`);
  await assert.rejects(t.as("anon", null, "select dev_badges()"), /permission denied/);
  for (const bad of [{ title: "" }, { title: "一二三四五六七八九十一二三" }, { back: "12345" }, { look: 9 }, { color: "red" }, { need: "x" }, { times: 0 }, { to_at: "2020-01-01" }])
    await assert.rejects(t.save({ ...XMAS, ...bad }), /check constraint/, JSON.stringify(bad));
});

const DRAFT = { ...XMAS, from: "2026-01-01", to: "2026-12-31" };

test("圖庫每一張加上數字牌都過得了檢查；亂填的不行", () => {
  const { lib, art } = new Function(`${read("../tools/badges/library.js")}; return { lib: BADGE_LIB, art: badgeArt }`)();
  for (const k of Object.keys(lib.pics)) for (const plate of ["", "7", "2026", "13579", "2468"]) {
    const a = art(k, lib.pics[k].color, plate), row = parseEvent({ ...DRAFT, art: a });
    assert.equal(typeof row, "object", `${k} ${plate}：${row}`);
    assert.equal(a.length, lib.pics[k].art.length + 1 + (plate ? 1 + Math.min(plate.length, 4) : 0));
  }
  const row = parseEvent(DRAFT) as Record<string, unknown>;
  assert.equal(row.from_at, "2025-12-31T16:00:00.000Z");
  assert.equal(row.to_at, "2026-12-31T16:00:00.000Z", "結束那天整天都算");
  for (const p of ["", "L1 2", "M1", "M1 2 3", "M1 2Z3", "M1 2C1 2 3 4 5", "M1 2Q1 2 3 4", "M1e9 2", "M1 999", "M1 2 " + "L1 1".repeat(2000), 5, null]) assert.equal(goodPath(p), false, String(p));
  const layer = (...l: unknown[]) => ({ art: [l] }), ok = XMAS.art[0], party = (x: object) => ({ party: { ...XMAS.party, ...x } });
  for (const bad of [{ title: " " }, { title: "字".repeat(13) }, { note: "" }, { note: "字".repeat(41) }, { back: "12345" }, { color: "red" }, { look: 6 }, { look: 2.5 }, { art: [] }, { art: "x" },
    { art: Array(121).fill(ok) }, layer("#FFF", "", 0, ok[3]), layer("", "", 1, ok[3]), layer("m", "", -1, ok[3]), layer("m", "", "1", ok[3]), layer("m", "", 1), { need: "vip" }, { times: 0 }, { times: 1.5 },
    { from: "2026-02-30" }, { from: "" }, { from: "2027-01-01" }, party({ title: "" }), party({ sub: "字".repeat(81) }), party({ sub: "a\nb\nc\nd\ne" }), party({ confetti: [] }), party({ confetti: ["red"] }), party({ enter: "x" }), party({ turns: 9 })])
    assert.equal(typeof parseEvent({ ...DRAFT, ...bad }), "string", JSON.stringify(bad).slice(0, 80));
  assert.equal((parseEvent({ ...DRAFT, party: null }) as any).party, null);
  assert.equal((parseEvent({ ...DRAFT, need: "login", times: "x" }) as any).times, 1);
});

test("後台從頭做一次：存草稿、試看、預約、停止、刪除", skip, async () => {
  const t = await open(), kinds: string[] = [], KEY = "a-long-enough-admin-key";
  const db = { rpc: async (fn: string, a: Record<string, unknown> = {}) => {
    if (fn === "beta_admin_rate" || !fn.startsWith("admin_badge_")) { kinds.push(String(a.p_kind ?? a.p_bucket ?? fn)); return { data: true, error: null }; }
    const k = Object.keys(a);
    try { return { data: JSON.parse(JSON.stringify(await t.admin(`${fn}(${k.map((x, i) => `${x} => $${i + 1}`).join(", ")})`, k.map((x) => x === "p" ? JSON.stringify(a[x]) : a[x])), (_, v) => typeof v === "bigint" ? Number(v) : v)), error: null }; }
    catch (e) { return { data: null, error: { message: String(e) } }; }
  } } as unknown as Db;
  const act = async (body: object, key = KEY) => (await admin(new Request("https://x/", { method: "POST", headers: { "x-admin-key": key, "content-type": "application/json" }, body: JSON.stringify(body) }),
    db, (k) => k === "BETA_ADMIN_KEY" ? KEY : undefined, null)).json();
  const step = async () => (await act({ action: "events" })).items[0]?.step;

  assert.equal((await act({ action: "events" }, "wrong")).error, "unauthorized");
  assert.equal((await act({ action: "event_save", ...DRAFT, title: "" })).error, "invalid");
  assert.equal(await step(), undefined);
  const { id: n } = await act({ action: "event_save", ...DRAFT });
  await t.backup(1, t.log("2026-05-01T10:00:00Z"));
  assert.equal((await act({ action: "event_count", id: n })).count, 1);
  assert.equal((await act({ action: "event_release", id: n })).message, "尚未有開發帳號的手機確認這枚徽章，請先在手機上確認。");
  assert.equal((await act({ action: "event_test", id: n })).ok, true);
  assert.equal(await step(), "sent");
  await t.mine(30);
  assert.equal(await step(), "seen");
  assert.equal((await act({ action: "event_save", ...DRAFT, id: n, title: "改名" })).id, n);
  assert.equal(await step(), "draft", "改過要重看");
  await act({ action: "event_test", id: n }); await t.mine(30);
  for (const at of ["x", 5, "2020-01-01T00:00:00Z", new Date(Date.now() + 400 * 86_400_000).toISOString()]) assert.equal((await act({ action: "event_release", id: n, at })).error, "invalid");
  assert.equal((await act({ action: "event_release", id: n, at: new Date(Date.now() + 86_400_000).toISOString() })).ok, true);
  assert.equal(await step(), "scheduled");
  assert.deepEqual(await t.mine(1), [], "時間還沒到");
  assert.equal((await act({ action: "event_stop", id: n })).ok, true);
  assert.equal((await act({ action: "event_release", id: n })).ok, true);
  assert.equal((await t.mine(1))[0].title, "改名");
  assert.equal((await act({ action: "event_delete", id: n })).error, "invalid", "發過的不能刪");
  assert.equal((await act({ action: "event_stop", id: n })).ok, true);
  assert.equal((await act({ action: "event_resume", id: n })).ok, true);
  for (const id of [undefined, "1", 1.5]) assert.equal((await act({ action: "event_test", id })).error, "not_found");

  // 圖庫每一張配上最長的文字，真的存得進去（請求有大小上限）
  const { lib, art } = new Function(`${read("../tools/badges/library.js")}; return { lib: BADGE_LIB, art: badgeArt }`)();
  for (const k of Object.keys(lib.pics)) {
    const r = await act({ action: "event_save", ...DRAFT, title: "名".repeat(12), note: "說".repeat(40), back: "一二三四", form: { pic: k, plate: "2026" }, art: art(k, lib.pics[k].color, "2026"),
      party: { title: "字".repeat(20), sub: "字".repeat(80), confetti: Array(6).fill("#E5485D"), enter: "rise", turns: 3 } });
    assert.ok(r.id, `${k}：${JSON.stringify(r)}`);
  }

  // 登入就有的：活動結束後才發，沒有人拿得到，先擋下來
  const m = (await act({ action: "event_save", ...DRAFT, need: "login", from: "2020-01-01", to: "2020-01-02" })).id;
  await act({ action: "event_test", id: m }); await t.mine(30);
  assert.match((await act({ action: "event_release", id: m })).message, /晚於活動結束/);
  assert.equal((await act({ action: "event_delete", id: m })).ok, true);
  assert.deepEqual([...new Set(kinds)].sort(), ["adm_log", "admin-review"]);
});
