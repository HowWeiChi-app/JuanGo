// 回報通知（67_回報通知.sql、beta-admin/report.ts）。用 PGlite 跑，設定方法見 store-sql.test.ts。
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { handle } from "../beta-admin/handler.ts";
import type { Db } from "../_shared/db.ts";

const path = process.env.PGLITE, skip = path ? false : "沒設 PGLITE";
const file = (f: string) => readFileSync(new URL(`../../${f}`, import.meta.url), "utf8");
const cut = (f: string, n: string) => {
  const s = file(f), i = s.search(new RegExp(`create or replace function public\\.${n}\\(`, "i")); assert.ok(i >= 0, n);
  const tag = /\$\w*\$/.exec(s.slice(i))![0], a = s.indexOf(tag, i);
  return s.slice(i, s.indexOf(tag, a + tag.length) + tag.length) + ";";
};
const A = "00000000-0000-0000-0000-00000000000a", B = "00000000-0000-0000-0000-00000000000b", D = "00000000-0000-0000-0000-0000000000d1", C = "00000000-0000-0000-0000-0000000000c1", L = "00000000-0000-0000-0000-0000000000d2";

test("通知回報的人：有手機推播、沒手機寄信、都沒有講清楚；清單看得到通知過沒有", { skip }, async () => {
  const { PGlite } = await import(pathToFileURL(path!).href);
  const pg = new PGlite();
  await pg.exec(`
    create role anon; create role authenticated; create role service_role; create schema auth; create schema 管理;
    create table auth.users (id uuid primary key, email text);
    create table juango_battle_players (user_id uuid, name text, pid text);
    create table juango_push_tokens (user_id uuid);
    create table juango_announcements (title text, body text, audience text, target_user uuid);
    create table juango_word_reports (id bigint, user_id uuid, word text, exam_ref text, kind text, note text, snapshot jsonb, app_version text, platform text, status text default 'pending', created_at timestamptz default now());
    create table juango_dev_reports (id uuid, user_id uuid, app text, platform text, version text, build text, message text, created_at timestamptz default now(), done_at timestamptz);
    create table juango_nickname_reports (reporter uuid, nickname text, status text);
    create function admin_review_list() returns jsonb language sql as $$ select '{"books":[],"promo":[]}'::jsonb $$;
    create table contact_messages (id uuid, topic text, app text, message text, nickname text, email text, created_at timestamptz default now(), done_at timestamptz);
    ${cut("57_監控後台.sql", "juango_monitor_reports")} ${cut("64_後台帳號操作.sql", "admin_notify")}
    ${cut("56_申請自動化.sql", "admin_report_status")} ${cut("56_申請自動化.sql", "admin_report_done")}
    insert into auth.users values ('${A}', 'a@x'), ('${B}', 'b@x'); insert into juango_push_tokens values ('${A}');
    insert into juango_word_reports (id, user_id, word, kind) values (1, '${A}', 'cushion', 'meaning'), (2, '${B}', 'pig', 'meaning'), (3, null, 'cock', 'meaning');
    insert into juango_dev_reports (id, user_id, app, message) values ('${D}', '${B}', 'juango', '壞了'), ('${L}', '${A}', 'lingo', '閃退');
    insert into contact_messages (id, topic, app, message, nickname, email) values ('${C}', 'bug', 'web', '你好你好', '小美', 'c@x');`);
  await pg.exec(file("67_回報通知.sql")); await pg.exec(file("67_回報通知.sql"));

  const mails: any[] = []; let broken = false;
  const db: Db = { async rpc(fn: string, a: Record<string, unknown> = {}) {
    if (fn === "beta_rate_hit") return { data: true, error: null };
    if (fn === "adm_log") { logs.push(String(a.p_action)); return { data: null, error: null }; }
    const k = Object.keys(a);
    try { return { data: ((await pg.query(`select ${fn}(${k.map((x, i) => `${x} => $${i + 1}`)}) x`, k.map((x) => a[x]))).rows[0] as any).x, error: null }; }
    catch (e) { return { data: null, error: { message: String(e) } }; }
  } } as Db;
  const logs: string[] = [];
  const env = (k: string) => ({ BETA_ADMIN_KEY: "test-admin-key-1234567890", PROMO_IP_SALT: "s" } as Record<string, string>)[k];
  const act = async (b: unknown) => (await handle(new Request("https://x", { method: "POST", headers: { "x-admin-key": "test-admin-key-1234567890", "content-type": "application/json" }, body: JSON.stringify({ action: "report", ...(b as object) }) }), db, env,
    async (m) => { if (broken) throw new Error("x"); mails.push(m); })).json();
  const notify = { title: "回報處理中", body: "我們正在處理。<b>" };
  const row = async (id: unknown) => (await db.rpc("admin_reports", { p_limit: 25, p_offset: 0 })).data as any && ((await db.rpc("admin_reports", { p_limit: 25, p_offset: 0 })).data as any).rows.find((r: any) => r.id === id);

  // 清單帶得出是誰、全文沒有截短；沒有帳號的聯絡表單帶對方填的 Email
  await pg.query("update juango_dev_reports set message = repeat('長', 900) where id = $1", [D]);
  assert.deepEqual([(await row(1)).email, (await row(D)).email, (await row(D)).detail.length, (await row(C)).email, (await row(C)).pid, (await row(3)).email], ["a@x", "b@x", 900, "c@x", undefined, undefined]);

  // 有手機：推播，狀態還是待處理
  assert.deepEqual(await act({ id: 1, status: "working", notify }), { ok: true, sent: "push" });
  assert.deepEqual((await pg.query("select title, target_user from juango_announcements")).rows, [{ title: "回報處理中", target_user: A }]);
  let r = await row(1);
  assert.deepEqual([r.status, r.told.kind, r.told.how, mails.length], ["pending", "working", "push", 0]);
  // 修好再通知一次，蓋掉上一次
  assert.equal((await act({ id: 1, status: "fixed", notify })).sent, "push");
  r = await row(1); assert.deepEqual([r.status, r.told.kind], ["fixed", "fixed"]);

  // 沒手機：寄到帳號的信箱；內容跳脫
  assert.equal((await act({ table: "juango_dev_reports", id: D, status: "fixed", notify })).sent, "mail");
  assert.deepEqual([mails[0].to, mails[0].subject, mails[0].html.includes("&lt;b&gt;"), mails[0].replyTo], ["b@x", "【捲字 JuanGo】回報處理中", true, "contact@howweichi.me"]);
  assert.equal((await act({ table: "contact_messages", id: C, status: "working", notify })).sent, "mail");
  assert.equal(mails[1].to, "c@x"); r = await row(C); assert.deepEqual([r.status, r.told.how], ["pending", "mail"]);

  // 零記的回報：有手機也不從捲字推播，寄信、署名零記
  assert.equal((await act({ table: "juango_dev_reports", id: L, status: "working", notify })).sent, "mail");
  assert.deepEqual([mails[2].to, mails[2].subject, mails[2].text.includes("零記 團隊")], ["a@x", "【零記】回報處理中", true]);

  // 沒有帳號，或信寄不出去：狀態照改、講沒送到；只通知的動作算失敗
  assert.deepEqual(await act({ id: 3, status: "fixed", notify }), { ok: true, sent: "none" });
  assert.equal((await row(3)).status, "fixed"); assert.equal((await row(3)).told, undefined);
  assert.equal((await act({ id: 3, status: "working", notify })).error, "invalid");
  broken = true;
  assert.equal((await act({ id: 2, status: "wontfix", notify })).sent, "none");
  assert.equal((await row(2)).told, undefined);

  // 不通知照舊；不對的不改狀態
  assert.deepEqual(await act({ id: 2, status: "pending" }), { ok: true });
  for (const bad of [{ id: 2, status: "working" }, { id: 2, status: "pending", notify }, { id: 2, status: "fixed", notify: { title: "", body: "x" } }, { id: 2, status: "fixed", notify: { title: "［名稱］", body: "x" } },
    { id: 2, status: "fixed", notify: { title: "x", body: "字".repeat(501) } }, { table: "auth.users", id: "1", status: "fixed" }, { table: "contact_messages", id: C, status: "wontfix" }]) assert.equal((await act(bad)).error, "invalid", JSON.stringify(bad));
  assert.equal((await row(2)).status, "pending");
  assert.equal((await act({ id: 99, status: "working", notify })).error, "not_found");
  assert.ok(logs.includes("report:working") && logs.includes("report:no"));

  // 課本單字的回報：帶哪一課；整課的回報沒有單字，標題用課名
  await pg.exec(`insert into juango_word_reports (id, user_id, word, exam_ref, kind, snapshot) values
    (81, '${A}', 'harbor', 'book:12', 'pos', '{"publisher":"龍騰文化","book":"高中英文 3","lesson":"L9"}'),
    (82, '${A}', null, 'book:12', 'missing', '{"publisher":"龍騰文化","book":"高中英文 3","lesson":"L9"}'), (83, '${A}', 'pig', '113-1', 'exam', '{}')`);
  const all = ((await db.rpc("admin_reports", { p_limit: 100, p_offset: 0 })).data as any).rows, by = (id: number) => all.find((r: any) => String(r.id) === String(id));
  assert.deepEqual([by(81).book_id, by(81).title, by(82).book_id, by(82).title, by(83).book_id], [12, "harbor", 12, "龍騰文化 高中英文 3 L9", undefined]);

  // 只有後端叫得到
  const open = (await pg.query("select proname from pg_proc where proname in ('admin_report_told', 'admin_report_notify', 'admin_reports') and (has_function_privilege('anon', oid, 'execute') or has_function_privilege('authenticated', oid, 'execute'))")).rows;
  assert.deepEqual(open, []);
});
