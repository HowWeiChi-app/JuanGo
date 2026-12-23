// POST admin-monitor：監控後台資料（本機 juango-monitor.html）。
// Header 要帶 x-admin-key: <BETA_ADMIN_KEY>，跟 beta-admin 同一把後台密碼，
// 不是 JuanGo 帳號登入。驗證通過才用 service role 查資料，
// 瀏覽器不持有任何能查資料的金鑰（publishable key 只用來通過 JWT 檢查）。
//
//   { action: 'verify' }                              → { ok: true }（登入覆蓋層驗密碼用，不查資料）
//   { action: 'stats' }                               → { ok: true, data } 總覽（同 SQL 51 juango_admin_stats 輸出）
//   { action: 'players', limit, offset, search }      → 所有玩家（分頁＋搜尋，含 AI 已用／預設剩餘）
//   { action: 'api_usage', limit, offset }            → AI 本月用量／剩餘（分頁）
//   { action: 'battles', limit, offset }              → 最近對戰（分頁）
//   { action: 'reports', limit, offset }              → 回報彙整（分頁）
//   { action: 'system' }                              → 系統／內容使用量
//   { action: 'versions' }                            → 每個使用者在每種手機上的捲字版本（SQL 60）
//   { action: 'table', table, limit, offset, search } → 資料表清單（table 空白）或內容（SQL 60，只開放清單內的表）
//
// 資料查詢走 SQL 53 的 juango_monitor_* 函式（只有 service_role 能執行）。
// 不能用 SQL 50/51/52 的 juango_admin_*：那批有 is_dev_tester() 閘門靠
// auth.uid()，service role 呼叫時 auth.uid() 是 null，永遠回傳 null。
// SQL 53 還沒執行時，RPC 會找不到函式，這裡回 config 錯誤講清楚。
//
// 錯誤：{ error, message }，error 是 unauthorized、rate、invalid、config、server。
// 同一個 IP 每小時最多 300 次（kind 'admin-monitor'，跟 beta-admin 的
// 'admin' 30 次分開算）。監控頁自動更新最快 1 分鐘一次：總覽頁每次 3 支
// （stats、versions、table），其他分頁 1～2 支（stats＋目前分頁；versions
// 快取 5 分鐘），一小時最多約 200 次，加上翻頁搜尋，300 夠用；
// beta-admin 的 30 次是給猜密碼和開 Pro 用的，不能共用，否則自動更新
// 幾分鐘就把開 Pro 的額度吃光。
import { body, clientIp, cors, type Env, fail, json, sameSecret, sha256 } from "../_shared/http.ts";
import { BETA_MESSAGES as M } from "../_shared/beta-rules.ts";
import type { Db } from "../_shared/db.ts";

export const RATE_LIMIT = 300;

const ACTIONS: Record<string, string> = {
  stats: "juango_monitor_stats",
  players: "juango_monitor_players",
  api_usage: "juango_monitor_api_usage",
  battles: "juango_monitor_battles",
  reports: "juango_monitor_reports",
  system: "juango_monitor_system",
  versions: "juango_monitor_versions",
  table: "juango_monitor_table",
};
const PAGED = new Set(["players", "api_usage", "battles", "reports", "table"]);

function clampInt(v: unknown, def: number, min: number, max: number): number {
  const n = typeof v === "number" && Number.isFinite(v) ? Math.floor(v) : def;
  return Math.min(max, Math.max(min, n));
}

export async function handle(req: Request, db: Db, env: Env): Promise<Response> {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors(req) });
  if (req.method !== "POST") return fail(req, "invalid", M.invalid);

  const secret = env("BETA_ADMIN_KEY");
  if (!secret) return fail(req, "config", "後端還沒設定好：缺少 BETA_ADMIN_KEY，請看 supabase/functions/README.md。");
  if (secret.length < 16) return fail(req, "config", `後端還沒設定好：BETA_ADMIN_KEY 太短（現在 ${secret.length} 個字元，至少要 16 個），請重新設定。`);

  const hit = await db.rpc("beta_rate_hit", { p_ip_hash: await sha256((env("PROMO_IP_SALT") ?? "") + clientIp(req)), p_kind: "admin-monitor", p_limit: RATE_LIMIT });
  if (hit.error) return fail(req, "server", M.server);
  if (hit.data !== true) return fail(req, "rate", M.rate);

  if (!sameSecret(req.headers.get("x-admin-key") ?? "", secret)) return fail(req, "unauthorized", M.unauthorized);
  const b = await body(req);
  if (!b) return fail(req, "invalid", M.invalid);

  if (b.action === "verify") return json(req, { ok: true });
  const fn = typeof b.action === "string" ? ACTIONS[b.action] : undefined;
  if (!fn) return fail(req, "invalid", M.invalid);

  const args: Record<string, unknown> = {};
  if (PAGED.has(b.action as string)) {
    args.p_limit = clampInt(b.limit, 25, 1, 100);
    args.p_offset = clampInt(b.offset, 0, 0, 1_000_000);
  }
  if (b.action === "players") {
    args.p_search = typeof b.search === "string" ? b.search.slice(0, 100) : "";
  }
  if (b.action === "table") {
    args.p_table = typeof b.table === "string" ? b.table.slice(0, 63) : "";
    args.p_search = typeof b.search === "string" ? b.search.slice(0, 100) : "";
  }

  const r = await db.rpc(fn, args);
  if (r.error) {
    if (/could not find the function|does not exist|PGRST202/i.test(r.error.message)) {
      return fail(req, "config", "監控資料函式還沒建立：請先執行 supabase/57_監控後台.sql 和 60_後台資料瀏覽.sql，再重新整理後台。");
    }
    return fail(req, "server", M.server);
  }
  if (r.data === null || r.data === undefined) return fail(req, "server", M.server);
  return json(req, { ok: true, data: r.data });
}
