// 用 node 測 admin-monitor：node --test supabase/functions/test/
// （部署時把這支放到 repo 的 supabase/functions/test/，import 路徑照 repo 結構寫。
//   資料庫換成記憶體假資料，行為照 SQL 53 的 juango_monitor_* 函式回傳形狀；
//   SQL 本身要在 Supabase 上測。）
import { test } from "node:test";
import assert from "node:assert/strict";
import { handle, RATE_LIMIT } from "../admin-monitor/handler.ts";
import { letters, unreachable, why, mailHealth } from "../_shared/brevo-log.ts";
import type { Db } from "../_shared/db.ts";
import { PERMS } from "../_shared/admin-auth.ts";

const KEY_VALUE = "test-admin-key-1234567890";
const USER = "11111111-1111-1111-1111-111111111111";
const env = (extra: Record<string, string | undefined> = {}) =>
  (k: string) => ({ BETA_ADMIN_KEY: KEY_VALUE, PROMO_IP_SALT: "salt", ...extra } as Record<string, string | undefined>)[k];

function fakeDb(opts: { missingFn?: boolean } = {}) {
  const calls: { fn: string; args: Record<string, unknown> }[] = [];
  const hits: string[] = [];
  const db: Db = {
    async rpc(fn, a: Record<string, unknown> = {}) {
      calls.push({ fn, args: a });
      const ok = (data: unknown) => ({ data, error: null });
      switch (fn) {
        case "beta_rate_hit": {
          const n = hits.filter((h) => h === a.p_ip_hash + a.p_kind).length;
          if (n >= (a.p_limit as number)) return ok(false);
          hits.push(a.p_ip_hash + a.p_kind);
          return ok(true);
        }
        case "admin_stats":
          return ok({ users_total: 10, battles_playing_human_now: 1, battles_playing_computer_now: 1, battles_playing_stale: 2 });
        case "juango_monitor_players":
          return ok({ total: 1, rows: [{ email: "a@example.com", ai_calls_month: 290, ai_remaining_default: 10 }] });
        case "juango_monitor_api_usage":
          return ok({ month: "2026-12", limit_default: 300, total_calls: 290, rows: [] });
        case "juango_monitor_battles":
          return ok({ total: 0, rows: [] });
        case "admin_reports":
          return ok({ total: 0, word_pending: 0, rows: [] });
        case "juango_monitor_system":
          return ok({ users_total: 10, players_total: 8 });
        case "juango_monitor_versions":
          return ok({ rows: [] });
        case "admin_person_more":
          return ok(a.p_user === USER ? { email: "a+b@example.com", pro_until: null, bought: [] } : null);
        case "juango_monitor_table":
          return ok({ total: 0, cols: [], rows: [] });
      }
      if (opts.missingFn) return { data: null, error: { message: "Could not find the function public." + fn } };
      throw new Error("unknown rpc " + fn);
    },
    signedUpload: async () => null,
    removeFiles: async () => {},
  };
  return { db, calls };
}

const post = (b: unknown, ip = "1.2.3.4", headers: Record<string, string> = {}) =>
  new Request("https://x.test/admin-monitor", {
    method: "POST",
    headers: { "content-type": "application/json", "x-forwarded-for": ip, origin: "http://localhost:4173", ...headers },
    body: JSON.stringify(b),
  });
const KEY = { "x-admin-key": KEY_VALUE };

test("admin-monitor：沒密碼／錯密碼擋下，對的密碼 verify 通過且不查資料", async () => {
  const { db, calls } = fakeDb();
  let r = await handle(post({ action: "verify" }), db, env());
  assert.equal(r.status, 401);
  r = await handle(post({ action: "verify" }, "1.2.3.4", { "x-admin-key": "wrong-password-0000" }), db, env());
  assert.equal(r.status, 401);
  r = await handle(post({ action: "verify" }, "1.2.3.4", KEY), db, env());
  assert.equal(r.status, 200);
  assert.deepEqual(await r.json(), { ok: true, name: "admin", owner: true, must_change: false, perms: Object.keys(PERMS) });
  // verify 只打 rate limit，不查任何資料函式
  assert.deepEqual(calls.map((c) => c.fn), ["beta_rate_hit", "beta_rate_hit", "beta_rate_hit"]);
});

test("admin-monitor：各 action 對到 SQL 53 函式，分頁參數有 clamp", async () => {
  const { db, calls } = fakeDb();
  let r = await handle(post({ action: "stats" }, "1.2.3.4", KEY), db, env());
  assert.equal((await r.json()).data.battles_playing_stale, 2);

  r = await handle(post({ action: "players", limit: 9999, offset: -5, search: "a".repeat(200) }, "1.2.3.4", KEY), db, env());
  const players = calls.find((c) => c.fn === "juango_monitor_players")!;
  assert.equal(players.args.p_limit, 100);
  assert.equal(players.args.p_offset, 0);
  assert.equal((players.args.p_search as string).length, 100);
  assert.equal((await r.json()).data.rows[0].ai_remaining_default, 10);

  for (const action of ["api_usage", "battles", "reports", "system"]) {
    r = await handle(post({ action, limit: 25, offset: 25 }, "1.2.3.4", KEY), db, env());
    assert.equal(r.status, 200, action);
  }
  r = await handle(post({ action: "nope" }, "1.2.3.4", KEY), db, env());
  assert.equal(r.status, 400);
});

test("admin-monitor：監控 SQL 未執行回 config 並講清楚", async () => {
  const { db } = fakeDb({ missingFn: true });
  // missingFn 只影響未知函式；這裡改用會 throw 的路徑驗證不到，
  // 所以直接測 error 訊息對應：把 stats 函式視為不存在
  const db2: Db = {
    ...db,
    async rpc(fn, a = {}) {
      if (fn === "beta_rate_hit") return db.rpc(fn, a);
      return { data: null, error: { message: "Could not find the function public.admin_stats in the schema cache" } };
    },
  };
  const r = await handle(post({ action: "stats" }, "1.2.3.4", KEY), db2, env());
  assert.equal(r.status, 500);
  const d = await r.json();
  assert.equal(d.error, "config");
  assert.match(d.message, /57_/);
});

test("admin-monitor：BETA_ADMIN_KEY 沒設或太短回 config", async () => {
  const { db } = fakeDb();
  let r = await handle(post({ action: "verify" }, "1.2.3.4", KEY), db, env({ BETA_ADMIN_KEY: undefined }));
  assert.equal((await r.json()).error, "config");
  r = await handle(post({ action: "verify" }, "1.2.3.4", { "x-admin-key": "short" }), db, env({ BETA_ADMIN_KEY: "short" }));
  const d = await r.json();
  assert.equal(d.error, "config");
  assert.match(d.message, /太短/);
});

test("admin-monitor：rate limit 是獨立 kind、每小時 300 次", async () => {
  const { db, calls } = fakeDb();
  for (let i = 0; i < RATE_LIMIT; i++) {
    const r = await handle(post({ action: "verify" }, "9.9.9.9", KEY), db, env());
    assert.equal(r.status, 200);
  }
  const r = await handle(post({ action: "verify" }, "9.9.9.9", KEY), db, env());
  assert.equal(r.status, 429);
  const hit = calls.find((c) => c.fn === "beta_rate_hit")!;
  assert.equal(hit.args.p_kind, "admin-monitor");
  assert.equal(hit.args.p_limit, 300);
});

test("admin-monitor：versions 不帶參數；table 帶表名、分頁與搜尋，超長會截掉", async () => {
  const { db, calls } = fakeDb();
  let r = await handle(post({ action: "versions", search: "x" }, "9.9.9.1", KEY), db, env());
  assert.equal(r.status, 200);
  assert.deepEqual(calls.at(-1), { fn: "juango_monitor_versions", args: {} });
  r = await handle(post({ action: "table", table: "t".repeat(200), limit: 999, offset: -5, search: "a".repeat(200) }, "9.9.9.1", KEY), db, env());
  assert.equal(r.status, 200);
  assert.deepEqual(calls.at(-1), { fn: "juango_monitor_table", args: { p_limit: 100, p_offset: 0, p_table: "t".repeat(63), p_search: "a".repeat(100) } });
  r = await handle(post({ action: "table" }, "9.9.9.1"), db, env());
  assert.equal(r.status, 401);
});

const full = "452-4.2.2 The recipient's inbox is out of storage space. Please direct the\n   452-4.2.2 recipient to";
const ev = (event: string, messageId: string, date: string, more = {}) => ({ email: "a+b@example.com", event, messageId, date, subject: "歡迎加入捲字，這是你的驗證碼：123456", ...more });

test("寄信紀錄：一封合成一筆，退信說中文，不露出驗證碼；後來收到了就不算收不到", () => {
  const list = letters([
    ev("softBounces", "m2", "2026-12-05T18:20:30.000+08:00", { reason: full }), ev("requests", "m2", "2026-12-05T18:20:30.075+08:00"),
    ev("requests", "m1", "2026-12-05T12:00:00+08:00"), ev("delivered", "m1", "2026-12-05T12:00:02+08:00"), ev("softBounces", "m1", "2026-12-05T12:00:01+08:00", { reason: "try later" }),
    ev("requests", "m3", "2026-12-05T19:00:00+08:00"), { event: "delivered" },
  ]);
  assert.deepEqual(list.map((l) => [l.state, l.why]), [["sending", undefined], ["failed", "收件人信箱已滿"], ["got", undefined]]);
  assert.equal(list[1].at, "2026-12-05T10:20:30.000Z");
  assert.ok(list.every((l) => l.subject === "歡迎加入捲字，這是你的驗證碼"));
  assert.equal(unreachable(list).length, 1);
  assert.equal(unreachable([{ ...list[2], at: "2026-12-06T00:00:00.000Z" }, ...list]).length, 0);
  assert.equal(why("hardBounces", "550 5.1.1 The email account that you tried to reach does not exist"), "信箱不存在，地址可能有誤");
  assert.match(why("blocked"), /停止寄送/);
  assert.match(why("softBounces", "421 busy"), /421 busy/);
  assert.match(why("error"), /原因不明/);
});

test("person、mail：Brevo 壞了其他照樣回；不收亂給的帳號；沒密碼不碰 Brevo", async () => {
  const { db } = fakeDb();
  const urls: string[] = [];
  let down = false;
  const http = (async (u: string) => {
    urls.push(String(u));
    if (down) throw new TypeError("offline");
    return Response.json({ events: [ev("hardBounces", "m", new Date().toISOString(), { reason: full })] });
  }) as unknown as typeof fetch;
  const e = env({ BREVO_API_KEY: ' "xkeysib-x" ' });
  const ask = async (b: unknown, h: Record<string, string> = KEY) => await (await handle(post(b, "9.9.9.9", h), db, e, http)).json();
  assert.equal((await ask({ action: "mail" }, {})).error, "unauthorized");
  assert.equal(urls.length, 0);
  assert.equal((await ask({ action: "person", user: "x' or 1=1" })).error, "invalid");
  assert.equal((await ask({ action: "person", user: USER.replace(/1$/, "2") })).error, "invalid");
  const p = await ask({ action: "person", user: USER });
  assert.deepEqual([p.data.email, p.data.bought, p.data.mail[0].why], [undefined, [], "收件人信箱已滿"]);
  assert.ok(urls[0].includes("email=a%2Bb%40example.com"));
  const m = await ask({ action: "mail" });
  assert.deepEqual([m.data.left, m.data.failed.length, m.data.daily.length, m.data.daily[13].n], [299, 1, 14, 1]);
  down = true;
  assert.deepEqual((await ask({ action: "mail" })).data, { left: null, failed: null, daily: null });
  assert.deepEqual((await ask({ action: "person", user: USER })).data, { pro_until: null, bought: [], mail: null });
});

test("每天寄幾封照台灣日期算；兩天前的退信不列進收不到信；讀滿 2500 筆時不列可能不完整的日子", async () => {
  const now = Date.parse("2026-12-24T03:00:00Z");
  const list = [ev("requests", "a", "2026-12-23T16:30:00Z"), ev("delivered", "b", "2026-12-23T15:30:00Z"), ev("hardBounces", "c", "2026-12-15T10:00:00Z", { reason: full })];
  const http = ((events: unknown[]) => (async () => Response.json({ events })) as unknown as typeof fetch);
  const m = await mailHealth(env({ BREVO_API_KEY: "k" }), http(list), now);
  assert.deepEqual([m.left, m.failed!.length, m.daily!.length, m.daily![0].day], [299, 0, 14, "2026-12-11"]);
  assert.deepEqual(m.daily!.filter((d) => d.n), [{ day: "2026-12-15", n: 1, failed: 1 }, { day: "2026-12-23", n: 1, failed: 0 }, { day: "2026-12-24", n: 1, failed: 0 }]);
  const many = Array.from({ length: 2500 }, (_, i) => ev("requests", "m" + i, i < 400 ? "2026-12-24T01:00:00Z" : "2026-12-22T01:00:00Z"));
  const big = await mailHealth(env({ BREVO_API_KEY: "k" }), http(many), now);
  assert.deepEqual([big.left, big.daily!.map((d) => d.day)], [0, ["2026-12-23", "2026-12-24"]]);
});

test("每日趨勢：只有管理員能看，天數限制在 7～90", async () => {
  const calls: any[] = [];
  const db = { rpc: (fn: string, a: any) => { calls.push([fn, a]); return Promise.resolve(fn === "beta_rate_hit" ? { data: true, error: null } : fn === "adm_session" ? { data: { username: "m", must_change: false, perms: ["system", "users"] }, error: null } : { data: { days: a?.p_days }, error: null }); } } as any;
  const ask = async (b: unknown, h: Record<string, string> = KEY) => await (await handle(post(b, "9.9.9.8", h), db, env())).json();
  assert.equal((await ask({ action: "trends", days: 999 })).data.days, 90);
  assert.equal((await ask({ action: "trends" })).data.days, 30);
  assert.equal((await ask({ action: "trends" }, { "x-admin-key": "adms_x" })).error, "forbidden");
});
