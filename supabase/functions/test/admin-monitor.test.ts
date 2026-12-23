// 用 node 測 admin-monitor：node --test supabase/functions/test/
// （部署時把這支放到 repo 的 supabase/functions/test/，import 路徑照 repo 結構寫。
//   資料庫換成記憶體假資料，行為照 SQL 53 的 juango_monitor_* 函式回傳形狀；
//   SQL 本身要在 Supabase 上測。）
import { test } from "node:test";
import assert from "node:assert/strict";
import { handle, RATE_LIMIT } from "../admin-monitor/handler.ts";
import type { Db } from "../_shared/db.ts";

const KEY_VALUE = "test-admin-key-1234567890";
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
        case "juango_monitor_stats":
          return ok({ users_total: 10, battles_playing_human_now: 1, battles_playing_computer_now: 1, battles_playing_stale: 2 });
        case "juango_monitor_players":
          return ok({ total: 1, rows: [{ email: "a@example.com", ai_calls_month: 290, ai_remaining_default: 10 }] });
        case "juango_monitor_api_usage":
          return ok({ month: "2026-12", limit_default: 300, total_calls: 290, rows: [] });
        case "juango_monitor_battles":
          return ok({ total: 0, rows: [] });
        case "juango_monitor_reports":
          return ok({ total: 0, word_pending: 0, rows: [] });
        case "juango_monitor_system":
          return ok({ users_total: 10, players_total: 8 });
        case "juango_monitor_versions":
          return ok({ rows: [] });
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
  assert.deepEqual(await r.json(), { ok: true });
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
      return { data: null, error: { message: "Could not find the function public.juango_monitor_stats in the schema cache" } };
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
