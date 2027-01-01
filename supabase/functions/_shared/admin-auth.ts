// 後台三個函式（beta-admin、admin-monitor、admin-data）共用的身分檢查。x-admin-key 有兩種：
//   管理員：BETA_ADMIN_KEY 本身（帳號 admin），什麼都能做
//   成員：登入後拿到的代碼（adms_ 開頭），只能做他的權限（PERMS）裡的動作，沒列的一律擋下（66_後台帳號.sql）
// 不依賴 Deno，node 也能測。
import { clientIp, type Env, fail, sameSecret, sha256 } from "./http.ts";
import { BETA_MESSAGES as M } from "./beta-rules.ts";
import type { Db } from "./db.ts";

export const OWNER = "admin";
export type Who = { name: string; owner: boolean; must_change: boolean; perms: string[]; token?: string };

/** 可以給成員的權限 → 能做的動作。帳號、系統設定、改資料表只有管理員能用，不放進來 */
export const PERMS: Record<string, readonly string[]> = {
  reports: ["reports", "report"],
  reply: [],                                    // 通知對方：回報、投稿、活動和名稱檢舉帶 notify 時另外檢查
  books: ["reviews", "book", "book_tell"],
  names: ["reviews", "name"],
  promo: ["reviews", "promo", "promo_proof"],   // 看得到 Email
  apply: ["list", "ignore", "mark_sent", "sync_pro"],   // 看得到 Email
  grant: ["grant"],
  invite: ["invite"],
  users: ["players", "versions", "api_usage", "person"],   // 看得到 Email
  rank: ["rank_lock"],
  announce: ["announces", "announce", "announce_again"],
  announce_all: ["announce_all", "announce_cancel"],
  events: ["events", "event_save", "event_test", "event_count", "event_delete"],
  event_release: ["event_release", "event_stop", "event_resume"],
  system: ["mail", "battles", "system"],        // 看得到收不到信的 Email
  data: ["data"],                               // 資料表只能看（admin-data 的 VIEWS），看得到 Email；手機一樣要登記
};
/** 每個成員都能做的：統計數字（沒有個人資料） */
const ANYONE = new Set(["stats"]);
export const can = (who: Who, perm: string) => who.owner || who.perms.includes(perm);
const allowed = (perms: string[], action: unknown) =>
  typeof action === "string" && (ANYONE.has(action) || perms.some((p) => Object.hasOwn(PERMS, p) && PERMS[p].includes(action)));
export type Limit = { kind: string; limit: number };

export async function hit(db: Db, env: Env, who: string, l: Limit): Promise<"ok" | "rate" | "server"> {
  const r = await db.rpc("beta_rate_hit", { p_ip_hash: await sha256((env("PROMO_IP_SALT") ?? "") + who), p_kind: l.kind, p_limit: l.limit });
  return r.error ? "server" : r.data === true ? "ok" : "rate";
}

/** 是誰；不能用就回要給 App 的錯誤。成員的次數照帳號算，同一個 Wi-Fi 的人不會互相用掉 */
export async function whoIs(req: Request, db: Db, env: Env, limit: Limit, action: unknown): Promise<Who | Response> {
  const secret = env("BETA_ADMIN_KEY");
  if (!secret) return fail(req, "config", "伺服器設定不完整：缺少 BETA_ADMIN_KEY，請看 supabase/functions/README.md。");
  if (secret.length < 16) return fail(req, "config", `伺服器設定不完整：BETA_ADMIN_KEY 太短（現在 ${secret.length} 個字元，至少要 16 個），請重新設定。`);
  const key = req.headers.get("x-admin-key") ?? "";

  if (!key.startsWith("adms_")) {
    const h = await hit(db, env, clientIp(req), limit);
    if (h !== "ok") return fail(req, h, M[h]);
    return sameSecret(key, secret) ? { name: OWNER, owner: true, must_change: false, perms: Object.keys(PERMS) } : fail(req, "unauthorized", M.unauthorized);
  }
  const token = await sha256(key);
  const s = await db.rpc("adm_session", { p_token: token });
  if (s.error) return fail(req, "server", M.server);
  const a = s.data as { username: string; must_change: boolean; perms?: string[] } | null;
  if (!a) return fail(req, "unauthorized", "登入已失效，請重新登入。");
  const h = await hit(db, env, "account:" + a.username, limit);
  if (h !== "ok") return fail(req, h, M[h]);
  const own = action === "verify" || action === "password" || action === "logout";
  if (a.must_change && !own) return fail(req, "must_change", "須先變更初始密碼。");
  const perms = a.perms ?? [];
  if (!own && !allowed(perms, action)) return fail(req, "forbidden", "此帳號沒有這項權限。");
  return { name: a.username, owner: false, must_change: a.must_change, perms, token };
}
