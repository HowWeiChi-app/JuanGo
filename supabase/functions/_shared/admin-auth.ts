// 後台三個函式（beta-admin、admin-monitor、admin-data）共用的身分檢查。x-admin-key 有兩種：
//   管理員：BETA_ADMIN_KEY 本身（帳號 admin），什麼都能做
//   成員：登入後拿到的代碼（adms_ 開頭），只能做各函式 MEMBER 清單裡的動作，沒列的一律擋下（66_後台帳號.sql）
// 不依賴 Deno，node 也能測。
import { clientIp, type Env, fail, sameSecret, sha256 } from "./http.ts";
import { BETA_MESSAGES as M } from "./beta-rules.ts";
import type { Db } from "./db.ts";

export const OWNER = "admin";
export type Who = { name: string; owner: boolean; must_change: boolean; token?: string };
export type Limit = { kind: string; limit: number };

export async function hit(db: Db, env: Env, who: string, l: Limit): Promise<"ok" | "rate" | "server"> {
  const r = await db.rpc("beta_rate_hit", { p_ip_hash: await sha256((env("PROMO_IP_SALT") ?? "") + who), p_kind: l.kind, p_limit: l.limit });
  return r.error ? "server" : r.data === true ? "ok" : "rate";
}

/** 是誰；不能用就回要給 App 的錯誤。成員的次數照帳號算，同一個 Wi-Fi 的人不會互相用掉 */
export async function whoIs(req: Request, db: Db, env: Env, limit: Limit, member: ReadonlySet<string>, action: unknown): Promise<Who | Response> {
  const secret = env("BETA_ADMIN_KEY");
  if (!secret) return fail(req, "config", "伺服器設定不完整：缺少 BETA_ADMIN_KEY，請看 supabase/functions/README.md。");
  if (secret.length < 16) return fail(req, "config", `伺服器設定不完整：BETA_ADMIN_KEY 太短（現在 ${secret.length} 個字元，至少要 16 個），請重新設定。`);
  const key = req.headers.get("x-admin-key") ?? "";

  if (!key.startsWith("adms_")) {
    const h = await hit(db, env, clientIp(req), limit);
    if (h !== "ok") return fail(req, h, M[h]);
    return sameSecret(key, secret) ? { name: OWNER, owner: true, must_change: false } : fail(req, "unauthorized", M.unauthorized);
  }
  const token = await sha256(key);
  const s = await db.rpc("adm_session", { p_token: token });
  if (s.error) return fail(req, "server", M.server);
  const a = s.data as { username: string; must_change: boolean } | null;
  if (!a) return fail(req, "unauthorized", "登入已失效，請重新登入。");
  const h = await hit(db, env, "account:" + a.username, limit);
  if (h !== "ok") return fail(req, h, M[h]);
  const own = action === "verify" || action === "password" || action === "logout";
  if (a.must_change && !own) return fail(req, "must_change", "須先變更初始密碼。");
  if (!own && !(typeof action === "string" && member.has(action))) return fail(req, "forbidden", "此帳號沒有這項權限。");
  return { name: a.username, owner: false, must_change: a.must_change, token };
}
