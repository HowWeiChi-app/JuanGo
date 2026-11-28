// 用 node 測單字上限提醒信：node --test supabase/functions/test/
// 資料庫換成假的。SQL 本身（24_單字上限提醒.sql）要在 Supabase 上測。
import { test } from "node:test";
import assert from "node:assert/strict";
import { daysLeft, freezeDate, run, warnEmail, type Due } from "../quota-warn/handler.ts";
import type { Db } from "../_shared/db.ts";
import type { Mail } from "../_shared/mail-type.ts";

const since = "2026-11-28T17:00:00Z"; // 台灣時間 11/29 01:00
const t0 = Date.parse(since);
const DAY = 86_400_000;
const row = (n: number, stage: number): Due => ({ user_id: `u${n}`, email: `u${n}@example.com`, words: 1200, over_since: since, stage });

function setup(due: Due[], fail = new Set<string>()) {
  const done: unknown[] = [], sent: Parameters<Mail>[0][] = [], calls: string[] = [];
  const db = {
    async rpc(fn: string, a: unknown) {
      calls.push(fn);
      if (fn === "quota_mail_take") return { data: due, error: null };
      if (fn === "quota_mail_done") { done.push(a); return { data: null, error: null }; }
      throw new Error("unknown rpc " + fn);
    },
  } as unknown as Db;
  const mail: Mail = async (m) => { if (fail.has(m.to)) throw new Error("boom"); sent.push(m); };
  return { db, mail, done, sent, calls };
}

test("日期用台灣時間，剩餘天數不足一天算一天", () => {
  assert.equal(freezeDate(since), "12 月 29 日");
  assert.equal(daysLeft(since, t0), 30);
  assert.equal(daysLeft(since, t0 + 23 * DAY), 7);
  assert.equal(daysLeft(since, t0 + 29 * DAY + 3600_000), 1);
});

test("信件內容：三個階段的標題，內文有數量、日期和兩個辦法", () => {
  assert.equal(warnEmail(row(1, 1), t0).subject, "捲字：單字超過上限，還有 30 天");
  assert.equal(warnEmail(row(1, 2), t0 + 23 * DAY).subject, "捲字：單字超過上限，還有 7 天");
  assert.equal(warnEmail(row(1, 3), t0 + 29 * DAY).subject, "捲字：12 月 29 日起改為唯讀（單字超過上限）");
  const m = warnEmail(row(1, 1), t0);
  for (const s of ["1200 個", "12 月 29 日", "訂閱 Pro", "1000 個以下", "不會被刪除", "請不要直接回覆"]) {
    assert.ok(m.text.includes(s) && m.html.includes(s), s);
  }
});

test("寄成功才記下來；一封失敗不影響其他封", async () => {
  const { db, mail, done, sent } = setup([row(1, 1), row(2, 2), row(3, 3)], new Set(["u2@example.com"]));
  const res = await run(db, mail, t0);
  assert.equal(res.status, 502);
  assert.equal(await res.text(), "sent 2, failed 1");
  assert.deepEqual(sent.map((m) => m.to), ["u1@example.com", "u3@example.com"]);
  assert.deepEqual(done, [{ p_user: "u1", p_stage: 1 }, { p_user: "u3", p_stage: 3 }]);
});

test("沒有要寄的；沒設定寄信就連資料都不取", async () => {
  const empty = setup([]);
  assert.equal(await (await run(empty.db, empty.mail)).text(), "sent 0");
  const none = setup([row(1, 1)]);
  assert.equal((await run(none.db, null)).status, 500);
  assert.deepEqual(none.calls, []);
});
