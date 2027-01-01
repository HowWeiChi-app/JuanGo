// POST promo-claim { token, peek, email }：官網兌換頁 /redeem/?t=<token>
//   peek = true：只看狀態 → { status: 'fresh', app, email }（email 是申請時填的，預先填進兌換頁）
//                或已經開通 → { status: 'granted', app, expires_at, already: true }
//   peek = false：用 email 找捲字帳號，直接開一年捲字 Pro（73_活動直接開Pro.sql 的 promo_grant_pro）
//                → { status: 'granted', app, expires_at, already }
// 同一個 token 只會開通一次，再按只回傳第一次的結果。找不到帳號不消耗連結。
// 錯誤：not_found、expired、no_account、used_account、rate、invalid、server。
import { body, clientIp, cors, type Env, fail, json, sha256 } from "../_shared/http.ts";
import { checkEmail, TOKEN } from "../_shared/rules.ts";
import type { Db } from "../_shared/db.ts";

type Lookup = { id: string; app: string; status: string; expired: boolean; email: string; pro_expires_at: string | null };
type Grant = { status?: string; expires_at?: string; already?: boolean; error?: string };

export async function handle(req: Request, db: Db, env: Env): Promise<Response> {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors(req) });
  if (req.method !== "POST") return fail(req, "invalid");
  const b = await body(req);
  if (!b) return fail(req, "invalid");
  if (typeof b.token !== "string" || !TOKEN.test(b.token)) return fail(req, "not_found");

  const hit = await db.rpc("promo_rate_hit", { p_ip_hash: await sha256((env("PROMO_IP_SALT") ?? "") + clientIp(req)), p_kind: "claim", p_limit: 30 });
  if (hit.error) return fail(req, "server");
  if (hit.data !== true) return fail(req, "rate");

  const hash = await sha256(b.token);
  const found = await db.rpc("promo_claim_lookup", { p_token_hash: hash });
  if (found.error) return fail(req, "server");
  const c = found.data as Lookup | null;
  if (!c) return fail(req, "not_found");
  if (c.status === "redeemed") return json(req, { status: "granted", app: c.app, expires_at: c.pro_expires_at, already: true });
  if (c.expired) return fail(req, "expired");
  if (b.peek === true) return json(req, { status: "fresh", app: c.app, email: c.email });

  const bad = checkEmail(b.email);
  if (bad) return fail(req, "invalid", bad, "email");
  const r = await db.rpc("promo_grant_pro", { p_token_hash: hash, p_email: (b.email as string).trim() });
  if (r.error) return fail(req, "server");
  const g = r.data as Grant | null;
  if (!g) return fail(req, "server");
  if (g.error) return fail(req, g.error, undefined, g.error === "no_account" || g.error === "used_account" ? "email" : undefined);
  return json(req, { status: "granted", app: c.app, expires_at: g.expires_at, already: g.already === true });
}
