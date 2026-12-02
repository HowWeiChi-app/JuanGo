// POST beta-admin：官網測試版後台（本機）。Header 要帶 x-admin-key: <BETA_ADMIN_KEY>。
//   { action: 'list' }        → { rows: [{ id, app, email, nickname, os, source, created_at, pro_granted_at }] }，新的在前
//   { action: 'grant', id }   → { ok: true, row, mailed }：一鍵開捲字 Pro
//     1. 用申請的 Email 找捲字帳號（auth.users），沒登入過 → no_account
//     2. RevenueCat 送 promotional entitlement juango_pro 三個月（app user id = Supabase user id），失敗 → revenuecat，什麼都不改
//     3. 寫進 entitlements（App 現在看這張表）、標記 pro_granted_at
//     4. 寄信通知（Brevo；寄不出去不影響已開好的 Pro，mailed 是 false）
//     已經開過的再按一次：直接回傳那一列，不會重複送。
//     零記的申請不能開（零記沒有捲字 Pro）→ invalid。
// 錯誤：{ error, message }，error 是 unauthorized、not_found、no_account、revenuecat、config、rate、invalid、server。
// 同一個 IP 每小時最多 30 次（擋猜密碼）。
import { body, clientIp, cors, type Env, fail, json, sameSecret, sha256 } from "../_shared/http.ts";
import { BETA_MESSAGES as M } from "../_shared/beta-rules.ts";
import type { Db } from "../_shared/db.ts";
import type { Mail } from "../_shared/mail-type.ts";

export const ENTITLEMENT = "juango_pro";
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
type Row = { id: string; app?: string; email: string; nickname: string; os: string; source: string; created_at: string; pro_granted_at: string | null };
type Lookup = Row & { user_id: string | null };

// 開三個月，跟 docs/帳號與資料庫管理.md「開 Pro」的 interval '3 months' 一樣。要改兩邊一起改
export const PRO_MONTHS = 3;

// 跟 Postgres 的 + interval 'N months' 一樣：月底遇到比較短的月份停在那個月最後一天（11/30 + 3 個月 = 2/28）
export function addMonths(ms: number, months: number): number {
  const d = new Date(ms), day = d.getUTCDate();
  d.setUTCDate(1);
  d.setUTCMonth(d.getUTCMonth() + months);
  const last = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth() + 1, 0)).getUTCDate();
  d.setUTCDate(Math.min(day, last));
  return d.getTime();
}

export function email(nickname: string) {
  const until = `${PRO_MONTHS} 個月`;
  const text = `${nickname}，你好：

謝謝你幫忙測試捲字！我們已經幫你開好捲字 Pro（${until}）。
打開捲字、用這個 Email 登入，Pro 就會出現；已經登入的話，重新打開 App 就好。

有任何問題，到 https://howweichi.me/contact/ 告訴我們。這封信是自動寄出的，請不要直接回覆。

HowWeiChi`;
  const esc = (s: string) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
  const html = `<div style="font:16px/1.6 -apple-system,'PingFang TC',sans-serif;color:#262421">
<p>${esc(nickname)}，你好：</p>
<p>謝謝你幫忙測試捲字！我們已經幫你開好<b>捲字 Pro（${until}）</b>。<br>打開捲字、用這個 Email 登入，Pro 就會出現；已經登入的話，重新打開 App 就好。</p>
<p style="font-size:14px;color:#5f5a50">有任何問題，到<a href="https://howweichi.me/contact/">聯絡表單</a>告訴我們。這封信是自動寄出的，請不要直接回覆。</p>
<p>HowWeiChi</p></div>`;
  return { subject: "你的捲字 Pro 開好了", text, html };
}

export async function handle(req: Request, db: Db, env: Env, mail: Mail | null, fetcher: typeof fetch = fetch): Promise<Response> {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors(req) });
  if (req.method !== "POST") return fail(req, "invalid", M.invalid);

  const secret = env("BETA_ADMIN_KEY");
  if (!secret) return fail(req, "config", "後端還沒設定好：缺少 BETA_ADMIN_KEY，請看 supabase/functions/README.md。");
  if (secret.length < 16) return fail(req, "config", `後端還沒設定好：BETA_ADMIN_KEY 太短（現在 ${secret.length} 個字元，至少要 16 個），請重新設定。`);

  const hit = await db.rpc("beta_rate_hit", { p_ip_hash: await sha256((env("PROMO_IP_SALT") ?? "") + clientIp(req)), p_kind: "admin", p_limit: 30 });
  if (hit.error) return fail(req, "server", M.server);
  if (hit.data !== true) return fail(req, "rate", M.rate);

  if (!sameSecret(req.headers.get("x-admin-key") ?? "", secret)) return fail(req, "unauthorized", M.unauthorized);
  const b = await body(req);
  if (!b) return fail(req, "invalid", M.invalid);

  if (b.action === "list") {
    const r = await db.rpc("beta_list");
    if (r.error) return fail(req, "server", M.server);
    return json(req, { rows: (r.data as Row[] | null) ?? [] });
  }
  if (b.action !== "grant") return fail(req, "invalid", M.invalid);

  if (typeof b.id !== "string" || !UUID.test(b.id)) return fail(req, "not_found", M.not_found);
  const found = await db.rpc("beta_grant_lookup", { p_id: b.id });
  if (found.error) return fail(req, "server", M.server);
  const a = found.data as Lookup | null;
  if (!a) return fail(req, "not_found", M.not_found);
  const { user_id, ...row } = a;
  if (row.app && row.app !== "juango") return fail(req, "invalid", M.no_pro);
  if (row.pro_granted_at) return json(req, { ok: true, row, mailed: false, already: true });
  if (!user_id) return fail(req, "no_account", M.no_account);

  const rcKey = env("REVENUECAT_SECRET_KEY");
  if (!rcKey) return fail(req, "config", "後端還沒設定好：缺少 REVENUECAT_SECRET_KEY，請看 supabase/functions/README.md。");
  const end = addMonths(Date.now(), PRO_MONTHS);
  try {
    const res = await fetcher(`https://api.revenuecat.com/v1/subscribers/${encodeURIComponent(user_id)}/entitlements/${ENTITLEMENT}/promotional`, {
      method: "POST",
      headers: { Authorization: `Bearer ${rcKey}`, "Content-Type": "application/json" },
      body: JSON.stringify({ end_time_ms: end }),
    });
    if (!res.ok) return fail(req, "revenuecat", M.revenuecat);
  } catch {
    return fail(req, "revenuecat", M.revenuecat);
  }

  const marked = await db.rpc("beta_mark_granted", { p_id: row.id, p_user: user_id, p_expires: new Date(end).toISOString() });
  if (marked.error || !marked.data) return fail(req, "server", M.server);
  const out = marked.data as Row;

  let mailed = false;
  if (mail) {
    try { await mail({ to: out.email, ...email(out.nickname) }); mailed = true; } catch { /* Pro 已經開好，信寄不出去只回報 */ }
  }
  return json(req, { ok: true, row: out, mailed });
}
