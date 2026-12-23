// 申請自動處理（56）。SQL 用 PGlite 跑，設定方法見 store-sql.test.ts。
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { judgePromo, REASONS, run } from "../auto-review/handler.ts";
import { handle as admin } from "../beta-admin/handler.ts";
import type { Db } from "../_shared/db.ts";

const path = process.env.PGLITE, skip = path ? false : "沒設 PGLITE";
const file = (f: string) => readFileSync(new URL(`../../${f}`, import.meta.url), "utf8").replace(/^create extension.*$/gm, "");
const uid = (n: number) => `00000000-0000-0000-0000-${String(n).padStart(12, "0")}`;
const KEY = "a-long-enough-admin-key", env = (k: string) => ({ ANTHROPIC_API_KEY: "k", REVENUECAT_SECRET_KEY: "rc", ALERT_EMAIL: "dev@example.com", BETA_ADMIN_KEY: KEY } as Record<string, string>)[k];
const WORDS = ["harbor", "anchor", "voyage", "sailor", "vessel"].map((w) => ({ w, pos: "n.", zh: ["中文"] }));

type Call = { url: string; body: any };
/** 假的網路：ai 決定 AI 回什麼（傳回數字就是 HTTP 狀態），rc 是 RevenueCat 的狀態 */
function net(o: { ai?: (input: string) => object | number | Promise<object | number>; rc?: () => number } = {}) {
  const calls: Call[] = [];
  const http = (async (url: string, init: RequestInit) => {
    const body = JSON.parse(String(init.body)); calls.push({ url, body });
    if (url.includes("revenuecat")) return new Response("{}", { status: o.rc?.() ?? 200 });
    const c = body.messages[0].content, a = await o.ai!(typeof c === "string" ? c : JSON.stringify(c));
    if (typeof a === "number") return new Response("{}", { status: a });
    return new Response(JSON.stringify({ stop_reason: "end_turn", content: [{ type: "text", text: JSON.stringify(a) }], ...(a as { stop?: string }).stop ? { stop_reason: (a as { stop: string }).stop } : {} }));
  }) as unknown as typeof fetch;
  return { http, calls, rc: () => calls.filter((c) => c.url.includes("revenuecat")), ai: () => calls.filter((c) => !c.url.includes("revenuecat")) };
}
function box() {
  const sent: { to: string; subject: string; text: string }[] = []; let down = false;
  const mail = async (m: { to: string; subject: string; text: string }) => { if (down) throw new Error("smtp"); sent.push(m); };
  return { sent, mails: { user: mail, dev: mail }, down: (x: boolean) => { down = x; } };
}
const OK = { verdict: "ok", reason: "none", words: [], detail: "" };

async function setup() {
  const { PGlite } = await import(pathToFileURL(path!).href);
  const pg = new PGlite();
  await pg.exec(`
    create role anon; create role authenticated; create role service_role; create schema 管理; create schema auth; create schema storage;
    grant usage on schema auth to anon, authenticated;
    create table auth.users (id uuid primary key, email text, email_confirmed_at timestamptz default now(), last_sign_in_at timestamptz default now(), created_at timestamptz default now());
    create function auth.uid() returns uuid language sql as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
    create table storage.buckets (id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);
    create schema cron; create table cron.job (jobname text, schedule text);
    create function cron.unschedule(n text) returns boolean language sql as $$ delete from cron.job where jobname = n; select true $$;
    create function cron.schedule(n text, s text, c text) returns bigint language sql as $$ insert into cron.job values (n, s); select 1::bigint $$;
    create table entitlements (user_id uuid references auth.users on delete cascade, entitlement text, source text, product_id text, status text, expires_at timestamptz, updated_at timestamptz default now(), primary key (user_id, entitlement));
    create function has_pro(p_user uuid, p_app text default 'juango_pro') returns boolean language sql stable as $$ select exists (select 1 from entitlements where user_id = p_user and entitlement = p_app and expires_at > now()) $$;
    create table juango_battle_bot_removed (name text primary key);
    create table juango_word_reports (id bigint, status text, created_at timestamptz default now()); create table juango_dev_reports (id bigint, done_at timestamptz, created_at timestamptz default now()); create table contact_messages (id uuid, done_at timestamptz);
    create table juango_battle_players (user_id uuid primary key references auth.users on delete cascade, name text, pid text, name_locked boolean default false);
    create table juango_user_backups (user_id uuid primary key);
    create table juango_battle_locked_names (name text primary key);
    create table juango_nickname_reports (id bigserial, reporter uuid, target uuid, nickname text, reason text, status text default 'pending', created_at timestamptz default now());
    create table juango_shared_lists (name text, expires_at timestamptz); create table juango_groups (name text); create table juango_group_lists (name text);`);
  for (const f of ["17_社群活動.sql", "21_測試版下載.sql", "49_課本投稿.sql"]) await pg.exec(file(f));
  const s = file("05_對戰基礎.sql"), i = s.indexOf("create or replace function public.battle_new_name()");
  await pg.exec(s.slice(i, s.indexOf("$$;", i) + 3));
  await pg.exec(file("55_名稱掃描.sql"));
  await pg.exec(file("68_後台設定.sql"));
  await pg.exec(file("56_申請自動化.sql")); await pg.exec(file("56_申請自動化.sql"));   // 可重跑
  const rows = async (q: string, a: unknown[] = []) => (await pg.query(q, a)).rows as any[];
  const fail = new Set<string>();
  const db = {
    rpc: async (fn: string, args: Record<string, unknown> = {}) => {
      if (fail.has(fn)) return { data: null, error: { message: "db down" } };
      const k = Object.keys(args);
      try {
        if (fn === "promo_approved") return { data: await rows("select * from promo_approved($1, $2)", Object.values(args)), error: null };   // 回傳多列
        const [r] = await rows(`select to_jsonb(x) as x from (select ${fn}(${k.map((x, n) => `${x} => $${n + 1}`).join(", ")}) as x) t`, k.map((x) => args[x] !== null && typeof args[x] === "object" ? JSON.stringify(args[x]) : args[x]));
        return { data: r.x, error: null };
      } catch (e) { return { data: null, error: { message: String(e) } }; }
    },
    signedView: async (b: string, p: string) => `https://x/${b}/${p}`,
  } as unknown as Db;
  /** 一個申請者：player 用過捲字、confirmed Email 驗證過 */
  const person = async (n: number, o: { player?: boolean; confirmed?: boolean; app?: string; account?: boolean } = {}) => {
    if (o.account !== false) await rows("insert into auth.users (id, email, email_confirmed_at) values ($1, $2, $3)", [uid(n), `P${n}@example.com`, o.confirmed === false ? null : new Date()]);
    if (o.account !== false && o.player !== false) await rows("insert into juango_battle_players values ($1, $2)", [uid(n), `玩家${n}`]);
    await rows("insert into beta_applicants (app, email, source, nickname, os, created_at) values ($1, $2, 'friend', $3, 'ios', now() - make_interval(mins => 1000 - $4))", [o.app ?? "juango", `p${n}@example.com`, `人${n}`, n]);
  };
  const later = () => pg.exec(`update beta_applicants set pro_try_at = pro_try_at - interval '1 hour', pro_granted_at = pro_granted_at - interval '1 hour';
    update juango_book_submissions set ai_try_at = ai_try_at - interval '1 hour'; update promo_claims set ai_try_at = ai_try_at - interval '1 hour'`);
  const book = async (n: number, name = "龍騰 B3", lesson = "L1") => {
    await pg.exec(`set test.uid = '${uid(n)}'`);
    return (await rows("select book_submit('', $1, $2, $3) x", [name, lesson, JSON.stringify(WORDS)]))[0].x as number;
  };
  return { pg, rows, db, person, later, book, fail };
}
const go = async (db: Db, b: ReturnType<typeof box>, n: ReturnType<typeof net>) => { const r = await run(db, env, b.mails, n.http); return [r.status, await r.text()]; };

test("自動開 Pro：只開用過捲字的，一天 20 個，超過寄一封通知，隔天繼續", { skip }, async () => {
  const { rows, db, person, pg } = await setup();
  for (let n = 1; n <= 22; n++) await person(n);
  await person(31, { player: false });       // 只用過零記
  await person(32, { confirmed: false });    // Email 沒驗證
  await person(33, { account: false });      // 還沒登入過
  await person(34, { app: "lingo" });
  await person(35); await rows("update beta_applicants set ignored_at = now() where email = 'p35@example.com'");
  await person(36); await rows("insert into entitlements values ($1, 'juango_pro', 'store', 'x', 'active', now() + interval '1 day')", [uid(36)]);
  const b = box(), n = net();
  assert.deepEqual(await go(db, b, n), [200, "beta 20, books 0, promo 0, reports 0"]);
  assert.equal(n.rc().length, 20);
  assert.ok(n.rc()[0].url.includes(uid(1)));   // 先申請的先開
  assert.equal(b.sent.filter((m) => m.subject === "你的捲字 Pro 開好了").length, 20);
  assert.match(b.sent.at(-1)!.text, /還有 2 個申請在排隊/);
  assert.equal(b.sent.at(-1)!.to, "dev@example.com");
  assert.equal((await rows("select count(*)::int n from entitlements where product_id = 'beta_tester' and expires_at > now() + interval '85 days'"))[0].n, 20);
  assert.deepEqual(await go(db, b, n), [200, "beta 0, books 0, promo 0, reports 0"]);
  assert.deepEqual([n.rc().length, b.sent.length], [20, 21]);   // 同一天不再開、不再通知
  await pg.exec("update beta_applicants set auto_claimed_at = auto_claimed_at - interval '1 day'");
  assert.deepEqual(await go(db, b, n), [200, "beta 2, books 0, promo 0, reports 0"]);
  assert.deepEqual((await rows("select email from beta_applicants where pro_granted_at is null order by email")).map((r) => r.email),
    [31, 32, 33, 34, 35, 36].map((x) => `p${x}@example.com`));
  // 後來才用捲字的，下一輪就會開
  await rows("insert into juango_battle_players values ($1, 'x')", [uid(31)]);
  assert.deepEqual(await go(db, b, n), [200, "beta 1, books 0, promo 0, reports 0"]);
});

test("RevenueCat 或資料庫失敗：用同一個到期日重試，不多佔名額；正在開的不會同時再開", { skip }, async () => {
  const { rows, db, person, later, fail } = await setup();
  await person(1);
  let rc = 500; const b = box(), n = net({ rc: () => rc });
  assert.deepEqual(await go(db, b, n), [200, "beta 0 failed 1, books 0, promo 0, reports 0"]);
  assert.deepEqual(await go(db, b, n), [200, "beta 0, books 0, promo 0, reports 0"]);   // 5 分鐘內不重試
  rc = 200; fail.add("beta_mark_granted"); await later();
  assert.deepEqual(await go(db, b, n), [200, "beta 0 failed 1, books 0, promo 0, reports 0"]);
  fail.clear(); await later();
  assert.deepEqual(await go(db, b, n), [200, "beta 1, books 0, promo 0, reports 0"]);
  assert.equal(new Set(n.rc().map((c) => c.body.end_time_ms)).size, 1);
  assert.equal(n.rc().length, 3);
  assert.equal(b.sent.length, 1);
  assert.equal((await rows("select count(*)::int n from beta_applicants where auto_claimed_at is not null"))[0].n, 1);
});

test("每個帳號一次：換 Email 再申請不會再開；信沒寄出去只補寄信", { skip }, async () => {
  const { rows, db, person, later } = await setup();
  await person(1);
  const b = box(), n = net(); b.down(true);
  await go(db, b, n);
  assert.deepEqual([n.rc().length, b.sent.length], [1, 0]);
  b.down(false); await later(); await go(db, b, n);
  assert.deepEqual([n.rc().length, b.sent.length], [1, 1]);
  await rows("update auth.users set email = 'new@example.com'"); await rows("delete from entitlements");
  await rows("insert into beta_applicants (email, source, nickname, os) values ('new@example.com', 'friend', '又來', 'ios')");
  await later(); await go(db, b, n);
  assert.deepEqual([n.rc().length, b.sent.length], [1, 1]);
});

const post = (body: object, key = KEY) => new Request("https://x/beta-admin", { method: "POST", headers: { "content-type": "application/json", "x-admin-key": key }, body: JSON.stringify(body) });
test("後台一鍵啟用：自動處理正在開同一筆時擋下；失敗可以馬上再按", { skip }, async () => {
  const { rows, db, person } = await setup();
  await person(1);
  const id = (await rows("select id from beta_applicants"))[0].id, b = box();
  let rc = 500; const n = net({ rc: () => rc });
  await go(db, b, n);
  let r = await (await admin(post({ action: "grant", id }), db, env, b.mails.user as never, n.http)).json();
  assert.match(r.message, /正在贈送 Pro/);
  await rows("update beta_applicants set pro_try_at = null");
  assert.equal((await (await admin(post({ action: "grant", id }), db, env, b.mails.user as never, n.http)).json()).error, "revenuecat");
  rc = 200;
  r = await (await admin(post({ action: "grant", id }), db, env, b.mails.user as never, n.http)).json();
  assert.deepEqual([r.ok, r.mailed], [true, true]);
  assert.equal(new Set(n.rc().map((c) => c.body.end_time_ms)).size, 1);
});

test("課本投稿：公開、退回、留給人；退回原因用固定句子；不帶帳號；信只寄一次", { skip }, async () => {
  const { rows, db, person, book } = await setup();
  await person(1); await rows("delete from beta_applicants");
  const ids = [await book(1, "好書"), await book(1, "錯字書"), await book(1, "怪書"), await book(1, "矛盾書")];
  const n = net({ ai: (s) => s.includes("錯字書") ? { verdict: "bad", reason: "wrong_words", words: ["harbor", "沒投稿的字"], detail: "壞話" }
    : s.includes("怪書") ? { verdict: "unsure", reason: "none", words: ["anchor"], detail: "意思怪" }
    : s.includes("矛盾書") ? { verdict: "ok", reason: "inappropriate", words: [], detail: "" } : OK });
  const b = box();
  assert.deepEqual(await go(db, b, n), [200, "beta 0, books 4, promo 0, reports 0"]);
  assert.ok(!JSON.stringify(n.ai()).includes("00000000-"));
  assert.deepEqual(await rows("select id::int, status, note from juango_book_submissions order by id"), [
    { id: ids[0], status: "approved", note: "" }, { id: ids[1], status: "rejected", note: `${REASONS.wrong_words}例如：harbor` },
    { id: ids[2], status: "pending", note: "" }, { id: ids[3], status: "pending", note: "" }]);
  assert.equal(b.sent.length, 1);
  assert.match(b.sent[0].text, /怪書 L1（5 個單字）：意思怪（anchor）/);
  await go(db, b, n);
  assert.deepEqual([n.ai().length, b.sent.length], [4, 1]);
  // 同一課已經公開：留給人
  await book(1, "好書"); await go(db, b, n);
  assert.match(b.sent[1].text, /同一課已經有公開的單字/);
});

test("課本投稿：AI 壞掉會重試，三次後留給人；拒答不公開；人先處理了就不動", { skip }, async () => {
  const { pg, rows, db, person, later, book } = await setup();
  await person(1); await rows("delete from beta_applicants");
  await book(1, "壞掉");
  const b = box(), down = net({ ai: () => 529 });
  for (let i = 0; i < 3; i++) { assert.equal((await go(db, b, down))[0], 502); await later(); }
  await go(db, b, down);
  assert.equal(down.ai().length, 3);
  assert.match(b.sent[0].text, /AI 沒有回應/);
  await book(1, "拒答"); await go(db, b, net({ ai: () => ({ ...OK, stop: "refusal" }) }));
  const id = await book(1, "人先退回");
  await go(db, b, net({ ai: async () => { await pg.exec(`select 管理.退回投稿(${id}, '人工')`); return OK; } }));
  assert.deepEqual((await rows("select book, status, note from juango_book_submissions order by id")).map((r) => [r.book, r.status, r.note]),
    [["壞掉", "pending", ""], ["拒答", "pending", ""], ["人先退回", "rejected", "人工"]]);
});

test("課本投稿：每人每天的份數，收回再投也算", { skip }, async () => {
  const { rows, db, person, book } = await setup();
  await person(1); await person(2); await rows("delete from beta_applicants");
  for (let i = 0; i < 10; i++) { await rows("select book_review_take()"); const id = await book(1, `書${i}`); await db.rpc("book_review_take"); await rows("delete from juango_book_submissions where id = $1", [id]); }
  await book(1, "第十一本");
  assert.equal((await db.rpc("book_review_take")).data, null);
  await book(2, "別人的");
  assert.equal(((await db.rpc("book_review_take")).data as { book: string }).book, "別人的");
});

test("社群活動：AI 只寫建議不改狀態；後台核准才寄啟用信，寄過的改不回來", { skip }, async () => {
  const { rows, db } = await setup();
  await rows("insert into promo_campaigns values ('c', 9, now() - interval '1 day', now() + interval '1 day', true)");
  const proof = "202701/00000000-0000-0000-0000-000000000001.png";
  await rows("insert into promo_claims (campaign, email, post_url, post_platform, likes, views, app, device, proof_image_path) values ('c', 'a@example.com', 'https://x', 'threads', 120, 0, 'juango', 'ios', $1)", [proof]);
  const b = box(), n = net({ ai: () => ({ likes: 120, views: -1, is_post: true, about_app: true, note: "數字清楚。" }) });
  const withFile = { ...db, readFile: async () => new Uint8Array([1, 2, 3]) } as Db;
  assert.deepEqual(await go(withFile, b, n), [200, "beta 0, books 0, promo 1, reports 0"]);
  const [c] = await rows("select id, status, ai_note from promo_claims");
  assert.deepEqual([c.status, c.ai_note], ["pending", "建議核准：截圖上讚 120。數字清楚。"]);
  assert.match(b.sent[0].subject, /1 件等你核准/);
  const act = async (o: object) => (await admin(post(o), db, env, b.mails.user as never, n.http)).json();
  assert.equal((await act({ action: "promo_proof", id: c.id })).url, `https://x/promo-proofs/${proof}`);
  assert.deepEqual(await act({ action: "promo", id: c.id, approve: true }), { ok: true, status: "sent", mailed: true });
  assert.equal(b.sent.at(-1)!.to, "a@example.com");
  assert.equal((await act({ action: "promo", id: c.id, approve: false })).error, "invalid");
  assert.equal((await rows("select status from promo_claims"))[0].status, "sent");
  for (const [p, want] of [[null, /沒有附截圖/], ["202701/x.heic", /HEIC/]] as const) {
    assert.match(await judgePromo({ db, env, http: n.http }, { id: "", platform: "threads", post_url: "", likes: 1, views: 1, proof: p }), want);
  }
});

test("後台審核：列表、核准退回、名稱；密碼錯就不給", { skip }, async () => {
  const { rows, db, person, book } = await setup();
  await person(1); const id = await book(1);
  await rows("insert into juango_name_checks (text, verdict, reason) values ('玩家1', 'unsure', '怪')");
  const act = async (o: object, key = KEY) => (await admin(post(o, key), db, env, null, fetch)).json();
  assert.equal((await act({ action: "reviews" }, "wrong")).error, "unauthorized");
  const all = await act({ action: "reviews" });
  assert.deepEqual([all.books[0].id, all.books[0].player, all.books[0].words.length, all.names[0].used_in, all.promo.length], [id, "玩家1", 5, "玩家名稱", 0]);
  assert.equal((await act({ action: "book", id, approve: false, note: " 少一課 " })).message, "已退回");
  assert.equal((await rows("select note from juango_book_submissions"))[0].note, "少一課");
  assert.equal((await act({ action: "book", id, approve: true })).message, "已公開");
  assert.match((await act({ action: "name", text: "玩家1", bad: true })).message, /已換掉 1 位/);
  assert.equal((await act({ action: "name", text: "玩家1" })).error, "invalid");
  await rows("insert into juango_word_reports values (7, 'pending')"); await rows("insert into juango_dev_reports values (3)");
  await rows("insert into juango_nickname_reports (reporter, target, nickname, reason) select gen_random_uuid(), user_id, '壞壞', x from juango_battle_players, unnest(array['vulgar', 'other']) x");
  const [r] = (await act({ action: "reviews" })).reported;
  assert.deepEqual([r.text, r.people, r.reasons.sort(), r.bot], ["壞壞", 2, ["other", "vulgar"], false]);
  // 一天最多寄一封，處理完就不寄
  const b = box(), n = net();
  assert.deepEqual(await go(db, b, n), [200, "beta 1, books 0, promo 0, reports 3"]);
  const mails = () => b.sent.filter((m) => /件新的回報/.test(m.subject));
  assert.match(mails()[0].text, /被檢舉的名稱 1 個[^]*問題回報 1 件[^]*單字回報 1 件/);
  await go(db, b, n); assert.equal(mails().length, 1);
  assert.equal((await act({ action: "report", table: "juango_dev_reports", id: 3, status: "fixed" })).ok, true);
  assert.ok((await rows("select done_at from juango_dev_reports"))[0].done_at);
  assert.equal((await act({ action: "report", table: "juango_dev_reports", id: 3, status: "wontfix" })).error, "invalid");
  assert.equal((await act({ action: "report", table: "contact_messages", id: "x", status: "fixed" })).error, "not_found");
  await act({ action: "name", text: "壞壞", bad: false });
  assert.deepEqual((await act({ action: "reviews" })).reported, []);
  assert.equal((await act({ action: "report", id: 7, status: "fixed" })).ok, true);
  assert.equal((await rows("select status from juango_word_reports"))[0].status, "fixed");
  assert.equal((await act({ action: "report", id: 8, status: "fixed" })).error, "not_found");
  assert.equal((await act({ action: "report", id: 7, status: "deleted" })).error, "invalid");
});

test("可疑異動：自動處理和後台按鈕不會誤報；直接拿伺服器金鑰寫表照樣通知", { skip }, async () => {
  const { pg, rows, db, person, book } = await setup();
  await pg.exec("create role supabase_auth_admin; alter role service_role bypassrls; create table juango_battle_matches (id int)");
  const audit = file("14_異動紀錄.sql"); await pg.exec(audit.slice(0, audit.indexOf("create or replace function public.audit_alert_take()")));
  await rows("insert into promo_campaigns values ('c', 9, now() - interval '1 day', now() + interval '1 day', true)");
  await person(1); const id = await book(1); await book(1, "另一本");
  await rows("insert into juango_name_checks (text, verdict) values ('玩家1', 'unsure')");
  await pg.exec(`delete from 管理.audit_log; grant usage on schema public to service_role; grant all on all tables in schema public to service_role;
    set request.jwt.claims = '{"role":"service_role"}'; set role service_role`);
  const b = box(), n = net({ ai: () => OK });
  assert.deepEqual(await go(db, b, n), [200, "beta 1, books 2, promo 0, reports 0"]);
  assert.equal((await db.rpc("promo_apply", { p_email: "a@example.com", p_post_url: "https://x", p_post_platform: "threads", p_likes: 120, p_views: 0, p_app: "juango", p_device: "ios", p_proof: null })).data, "ok");
  await pg.exec("reset role"); const claim = (await rows("select id from promo_claims"))[0].id; await pg.exec("set role service_role");
  const act = async (o: object) => (await admin(post(o), db, env, b.mails.user as never, n.http)).json();
  assert.equal((await act({ action: "book", id, approve: false })).message, "已退回");
  assert.match((await act({ action: "name", text: "玩家1", bad: true })).message, /已換掉/);
  assert.equal((await act({ action: "promo", id: claim, approve: true })).status, "sent");
  await pg.exec("reset role");
  assert.ok((await rows("select count(*)::int n from 管理.audit_log where role = 'service_role'"))[0].n >= 6);
  assert.deepEqual(await rows(`select "資料表", "原因" from 管理.可疑異動`), []);
  await pg.exec("set role service_role; update entitlements set status = 'canceled'; reset role");
  assert.deepEqual((await rows(`select "資料表" t from 管理.可疑異動`)).map((r) => r.t), ["public.entitlements"]);
});

test("App 的角色叫不動任何自動處理的函式", { skip }, async () => {
  const { pg, rows } = await setup();
  const fns = await rows(`select p.oid::regprocedure::text f from pg_proc p where pronamespace = 'public'::regnamespace and proname ~ '^(auto_|admin_|beta_|book_review|promo_|name_scan)' and proname <> 'promo_scrubbed'`);
  assert.ok(fns.length > 25);
  for (const role of ["anon", "authenticated"]) for (const { f } of fns) {
    assert.equal((await rows("select has_function_privilege($1, $2, 'execute') x", [role, f]))[0].x, false, `${role} ${f}`);
  }
  for (const t of ["juango_auto_notice", "juango_book_review_days"]) await assert.rejects(pg.exec(`set role anon; select * from ${t}`), /permission denied/).finally(() => pg.exec("reset role"));
});

test("缺金鑰就不開始", async () => {
  const none = { rpc: async () => { throw new Error("不該叫到資料庫"); } } as unknown as Db;
  assert.equal((await run(none, () => undefined, box().mails)).status, 500);
});

test("封測信：沒設群組不寄；設了就寄給還沒寄的 Android，失敗下次再寄，一天最多 50 封", { skip }, async () => {
  const { rows, db } = await setup();
  const add = (n: number, os = "android", more = "") => rows(`insert into beta_applicants (app, email, source, nickname, os${more && ", " + more}) values ('juango', $1, 'friend', $2, $3${more && ", now()"})`, [`a${n}@example.com`, `安${n}`, os]);
  await add(1); await add(2); await add(3, "ios"); await add(4, "android", "ignored_at"); await add(5, "android", "play_invited_at");
  const sent: { to: string; text: string }[] = [];
  let down = "";
  const user = async (m: { to: string; text: string }) => { if (m.to === down) throw new Error("brevo down"); sent.push(m); };
  const n = net();
  const goWith = async (group?: string) => { const r = await run(db, (k) => k === "PLAY_GROUP" ? group : env(k), { user, dev: async () => {} }, n.http); return await r.text(); };
  const play = () => sent.filter((m) => m.text.includes("groups.google.com")).map((m) => m.to);
  assert.doesNotMatch(await goWith(), /play/);
  assert.deepEqual(play(), []);
  down = "a2@example.com";
  assert.match(await goWith("juango-test@googlegroups.com"), /play 1/);
  assert.deepEqual(play(), ["a1@example.com"]);
  down = "";
  await goWith("juango-test@googlegroups.com"); await goWith("juango-test@googlegroups.com");
  assert.deepEqual(play(), ["a1@example.com", "a2@example.com"]);
  await rows("insert into beta_applicants (app, email, source, nickname, os) values ('juango', 'link@example.com', 'friend', '點 evil.com 領獎', 'android')");
  await goWith("juango-test@googlegroups.com");
  const link = sent.find((m) => m.to === "link@example.com")!;
  assert.ok(link.text.startsWith("你好：") && !link.text.includes("evil"), "暱稱像網址就不放");
  for (let i = 10; i < 70; i++) await add(i);
  for (let i = 0; i < 8; i++) await goWith("juango-test@googlegroups.com");
  assert.equal((await rows("select count(*)::int n from beta_applicants where play_invited_at is not null"))[0].n, 50);
  // 後台改上限、關掉：馬上照新的
  await rows("select adm_setting_save('auto_play_daily', 52)"); await goWith("juango-test@googlegroups.com");
  assert.equal((await rows("select count(*)::int n from beta_applicants where play_invited_at is not null"))[0].n, 52);
  await rows("select adm_setting_save('auto_play_daily', 60)"); await rows("select adm_setting_save('auto_play', 0)"); await goWith("juango-test@googlegroups.com");
  assert.equal((await rows("select count(*)::int n from beta_applicants where play_invited_at is not null"))[0].n, 52);
  assert.deepEqual((await rows("select has_function_privilege('anon', 'play_invite_take(int, int)', 'execute') a, has_function_privilege('authenticated', 'play_invite_undo(uuid)', 'execute') b"))[0], { a: false, b: false });
});
