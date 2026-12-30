// 投稿、分享活動駁回、名稱檢舉處理後通知對方（67_回報通知.sql、beta-admin/notify.ts）。用 PGlite 跑，設定方法見 store-sql.test.ts。
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { handle } from "../beta-admin/handler.ts";
import type { Db } from "../_shared/db.ts";

const path = process.env.PGLITE, skip = path ? false : "沒設 PGLITE";
const file = (f: string) => readFileSync(new URL(`../../${f}`, import.meta.url), "utf8");
const cut = (f: string, n: string) => {
  const s = file(f), i = s.search(new RegExp(`create or replace function ${n.replace(".", "\\.")}\\(`, "i")); assert.ok(i >= 0, n);
  const tag = /\$\w*\$/.exec(s.slice(i))![0], a = s.indexOf(tag, i);
  return s.slice(i, s.indexOf(tag, a + tag.length) + tag.length) + ";";
};
const id = (n: string) => `00000000-0000-0000-0000-0000000000${n}`, A = id("0a"), B = id("0b"), P = id("b1"), Q = id("b2");

test("投稿、活動駁回、名稱檢舉：處理後通知對方", { skip }, async () => {
  const { PGlite } = await import(pathToFileURL(path!).href);
  const pg = new PGlite();
  await pg.exec(`
    create role anon; create role authenticated; create role service_role; create schema auth; create schema 管理;
    create table auth.users (id uuid primary key, email text);
    create table juango_battle_players (user_id uuid, name text, pid text, name_locked boolean default false);
    create table juango_push_tokens (user_id uuid);
    create table juango_announcements (title text, body text, audience text, target_user uuid);
    create table juango_word_reports (id bigint, user_id uuid, word text, exam_ref text, kind text, note text, snapshot jsonb, app_version text, platform text, status text default 'pending', created_at timestamptz default now());
    create table juango_dev_reports (id uuid, user_id uuid, app text, platform text, version text, build text, message text, created_at timestamptz default now(), done_at timestamptz);
    create table contact_messages (id uuid, topic text, app text, message text, nickname text, email text, created_at timestamptz default now(), done_at timestamptz);
    create table juango_nickname_reports (id bigserial, reporter uuid, target uuid, nickname text, reason text, status text default 'pending', created_at timestamptz default now());
    create table juango_name_checks (text text primary key, verdict text, reason text, renamed int default 0, checked_at timestamptz default now());
    create table juango_battle_locked_names (name text primary key); create table juango_battle_bot_removed (name text);
    create table juango_book_submissions (id bigserial, replaces bigint, catalog_id bigint, user_id uuid, publisher text, book text, lesson text, words jsonb default '[]', word_count int default 0, status text default 'pending', note text default '', ai_verdict text, ai_reason text, created_at timestamptz default now(), reviewed_at timestamptz);
    create table promo_claims (id uuid, email text, post_url text, post_platform text, likes int, views int, app text, device text, status text default 'pending', review_note text, ai_note text, proof_image_path text, created_at timestamptz default now(), sent_at timestamptz);
    create function name_scan_sources() returns table (kind text, text text) language sql as $$ select ''::text, ''::text where false $$;
    -- 正式資料庫上原本的表：條件只有三種
    create table 管理.report_replies (report_table text not null, report_id text not null, kind text not null check (kind in ('working', 'fixed', 'wontfix')), how text not null check (how in ('push', 'mail')), at timestamptz not null default now(), primary key (report_table, report_id));
    ${cut("57_監控後台.sql", "public.juango_monitor_reports")} ${cut("64_後台帳號操作.sql", "public.admin_notify")}
    ${cut("49_課本投稿.sql", "管理.核准投稿")} ${cut("49_課本投稿.sql", "管理.退回投稿")} ${cut("55_名稱掃描.sql", "public.name_reports_close")} ${cut("55_名稱掃描.sql", "管理.名稱沒問題")}
    create function 管理.擋下名稱(p text) returns text language sql as $$ select name_reports_close(p, 'confirmed'); select '好' $$;
    ${["admin_review_list", "admin_book_decide", "admin_name_decide", "admin_promo_decide"].map((f) => cut("56_申請自動化.sql", "public." + f)).join("\n")}
    insert into auth.users values ('${A}', 'a@x'), ('${B}', 'b@x'); insert into juango_push_tokens values ('${A}');
    insert into juango_book_submissions (user_id, publisher, book, lesson) values ('${A}', '龍騰', 'B3', 'L7'), ('${B}', '龍騰', 'B3', 'L8'), (null, '龍騰', 'B3', 'L9');
    insert into promo_claims (id, email, app) values ('${P}', 'p@x', 'juango'), ('${Q}', 'q@x', 'juango');
    insert into juango_nickname_reports (reporter, nickname) values ('${A}', '壞名'), ('${A}', '壞名'), ('${B}', '壞名'), ('${B}', '好名');`);
  await pg.exec(file("67_回報通知.sql")); await pg.exec(file("67_回報通知.sql"));

  const mails: any[] = [], perms = { list: ["books", "promo", "names"] };
  const db: Db = { async rpc(fn: string, a: Record<string, unknown> = {}) {
    if (fn === "beta_rate_hit") return { data: true, error: null };
    if (fn === "adm_log") return { data: null, error: null };
    if (fn === "adm_session") return { data: { username: "m", must_change: false, perms: perms.list }, error: null };
    const k = Object.keys(a);
    try { return { data: ((await pg.query(`select ${fn}(${k.map((x, i) => `${x} => $${i + 1}`)}) x`, k.map((x) => a[x]))).rows[0] as any).x, error: null }; }
    catch (e) { return { data: null, error: { message: String(e) } }; }
  } } as Db;
  const env = (k: string) => ({ BETA_ADMIN_KEY: "test-admin-key-1234567890", PROMO_IP_SALT: "s" } as Record<string, string>)[k];
  const act = async (b: unknown, key = "test-admin-key-1234567890") => (await handle(new Request("https://x", { method: "POST", headers: { "x-admin-key": key, "content-type": "application/json" }, body: JSON.stringify(b) }), db, env, async (m) => { mails.push(m); })).json() as any;
  const list = async () => await act({ action: "reviews" });
  const book = async (n: number) => (await list()).books.find((x: any) => x.id === n);
  const pushes = async () => (await pg.query("select title, target_user from juango_announcements")).rows as any[];
  const n = { title: "課本投稿已公開", body: "謝謝" };

  // 不帶 notify（舊版 Adm）：照舊，不送
  assert.equal((await act({ action: "book", id: 1, approve: true })).ok, true);
  assert.deepEqual([(await pushes()).length, mails.length, (await book(1)).told], [0, 0, undefined]);
  // 沒有通知權限的成員：投稿不能被改
  assert.equal((await act({ action: "book", id: 2, approve: true, notify: n }, "adms_x")).error, "forbidden");
  assert.equal((await book(2)).status, "pending");
  assert.equal((await act({ action: "book", id: 2, approve: true }, "adms_x")).ok, true);   // 不通知就可以
  await pg.exec("update juango_book_submissions set status = 'pending' where id = 2");
  // 內容不對：一樣不改
  assert.equal((await act({ action: "book", id: 2, approve: true, notify: { title: "［名稱］", body: "x" } })).error, "invalid");
  assert.equal((await book(2)).status, "pending");

  // 已經公開的補發：狀態要對；有手機推播
  assert.equal((await act({ action: "book_tell", id: 1, kind: "rejected", notify: n })).error, "not_found");
  assert.equal((await act({ action: "book_tell", id: 1, kind: "approved" })).error, "invalid");
  assert.deepEqual(await act({ action: "book_tell", id: 1, kind: "approved", notify: n }), { ok: true, sent: "push" });
  assert.deepEqual(await pushes(), [{ title: "課本投稿已公開", target_user: A }]);
  assert.deepEqual([(await book(1)).told.kind, (await book(1)).told.how], ["approved", "push"]);
  // 退回：原因有存；沒手機寄信
  assert.equal((await act({ action: "book", id: 2, approve: false, note: "缺字", notify: { title: "未通過", body: "原因：缺字" } })).sent, "mail");
  assert.deepEqual([(await book(2)).status, (await book(2)).note, (await book(2)).told.kind, mails[0].to, mails[0].subject], ["rejected", "缺字", "rejected", "b@x", "【捲字 JuanGo】未通過"]);
  // 帳號刪掉了：照樣處理，講沒送到；只補發就算失敗
  assert.equal((await act({ action: "book", id: 3, approve: true, notify: n })).sent, "none");
  assert.equal((await act({ action: "book_tell", id: 3, kind: "approved", notify: n })).error, "invalid");
  // 對方剛好收回：不能說成功，也不送
  await pg.exec("delete from juango_book_submissions where id = 2");
  assert.equal((await act({ action: "book", id: 2, approve: true, notify: n })).error, "not_found");
  assert.equal(mails.length, 1);

  // 活動：只駁回時原因不外流；駁回並通知只寄一封；核准不能帶通知（本來就會寄啟用信）
  assert.deepEqual(await act({ action: "promo", id: P, approve: false, note: "內部原因" }), { ok: true, status: "rejected", mailed: false });
  assert.equal(mails.length, 1);
  assert.equal((await act({ action: "promo", id: Q, approve: true, notify: n })).error, "invalid");
  assert.equal((await act({ action: "promo", id: Q, approve: false, notify: { title: "申請未通過", body: "讚數不足" } })).sent, "mail");
  assert.deepEqual([mails.length, mails[1].to], [2, "q@x"]);

  // 名稱檢舉：每個檢舉的人一則，結案後不會再送
  const bad = await act({ action: "name", text: "壞名", bad: true, notify: { title: "檢舉處理結果", body: "已停用" } });
  assert.deepEqual([bad.told, bad.people, mails.length, mails[2].to, (await pushes()).length], [2, 2, 3, "b@x", 2]);
  assert.equal((await act({ action: "name", text: "壞名", bad: true, notify: n })).people, 0);
  const good = await act({ action: "name", text: "好名", bad: false });   // 不通知照舊
  assert.deepEqual([good.ok, good.told, mails.length], [true, undefined, 3]);

  const open = (await pg.query("select proname from pg_proc where proname in ('admin_reviews', 'admin_name_reporters', 'with_told', 'admin_report_notify') and (has_function_privilege('anon', oid, 'execute') or has_function_privilege('authenticated', oid, 'execute'))")).rows;
  assert.deepEqual(open, []);
});
