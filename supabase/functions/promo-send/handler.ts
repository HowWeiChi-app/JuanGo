// POST promo-send：開發者自己呼叫（不是給官網用的）。Header 要帶 x-admin-secret: <PROMO_ADMIN_SECRET>。
//   { action: 'send', claim_ids?: string[], limit?: number, dry_run?: boolean }
//     把 status = 'approved' 的申請產生一次性 token、寄啟用信（Brevo，寄件人 no-reply@howweichi.me）、改成 'sent'。寄信失敗會退回 'approved'。
//     回傳 { sent: [id], failed: [{ id, error }], skipped: [id] }，不會回傳 token。
//   { action: 'cleanup' }：活動結束 90 天後刪除申請資料和截圖檔案。
import { body, type Env, newToken, sha256 } from "../_shared/http.ts";
import type { Db } from "../_shared/db.ts";
import type { Mail } from "../_shared/mail-type.ts";

const SITE = "https://howweichi.me";
const APP_NAME: Record<string, string> = { juango: "捲字 JuanGo", lingo: "零記 LinGo" };
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

const out = (b: unknown, status = 200) => new Response(JSON.stringify(b), { status, headers: { "Content-Type": "application/json; charset=utf-8" } });

function same(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return d === 0;
}

// Email 範本（website-next.md 3.4）。Pro 由伺服器直接開（73_活動直接開Pro.sql），一年後自動結束，不經過商店、不會扣款。
export const RENEW_LINE = "一年期滿後自動結束，不會轉為付費訂閱，也不會扣款。";
export function email(app: string, url: string) {
  const name = APP_NAME[app] ?? "HowWeiChi";
  const text = `您好：

感謝您向同學介紹捲字。您的申請已通過審核，請開啟下方連結，啟用一年期的${name} Pro：

${url}

開啟連結後，請填寫您登入捲字所用的 Email，Pro 將直接開通至該帳號。若您尚未登入過捲字，請先於 App 內以該 Email 登入。
連結 30 天內有效，且僅能使用一次。
${RENEW_LINE}

如有問題，請至 ${SITE}/contact/ 聯絡我們。此信件由系統自動寄出，請勿直接回覆。

HowWeiChi`;
  const esc = (s: string) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
  const html = `<div style="font:16px/1.6 -apple-system,'PingFang TC',sans-serif;color:#262421">
<p>您好：</p><p>感謝您向同學介紹捲字。您的申請已通過審核，請點選下方按鈕，啟用一年期的${esc(name)} Pro：</p>
<p><a href="${esc(url)}" style="display:inline-block;padding:12px 22px;border-radius:999px;background:#960e25;color:#fff;text-decoration:none">啟用免費一年</a></p>
<p style="font-size:14px;color:#5f5a50">若按鈕無法開啟，請複製以下網址：<br>${esc(url)}</p>
<p>開啟連結後，請填寫您登入捲字所用的 Email，Pro 將直接開通至該帳號。若您尚未登入過捲字，請先於 App 內以該 Email 登入。<br>連結 30 天內有效，且僅能使用一次。<br>${esc(RENEW_LINE)}</p>
<p style="font-size:14px;color:#5f5a50">如有問題，請透過<a href="${esc(SITE)}/contact/">聯絡表單</a>聯絡我們。此信件由系統自動寄出，請勿直接回覆。</p>
<p>HowWeiChi</p></div>`;
  return { subject: `【${name}】一年期 Pro 啟用通知`, text, html };
}

type Claim = { id: string; email: string; app: string };
async function sendClaims(db: Db, mail: Mail, claims: Claim[]) {
  const sent: string[] = [], skipped: string[] = [], failed: { id: string; error: string }[] = [];
  for (const c of claims) {
    const token = newToken();
    const mark = await db.rpc("promo_mark_sent", { p_claim_id: c.id, p_token_hash: await sha256(token) });
    if (mark.error || !mark.data) { skipped.push(c.id); continue; }   // 已經不是 approved（例如同時跑了兩次）
    const m = email(c.app, `${SITE}/redeem/?t=${token}`);
    let ok = false, why = "";
    try { await mail({ to: c.email, ...m }); ok = true; } catch (e) { why = String(e instanceof Error ? e.message : e); }
    if (ok) sent.push(c.id);
    else { failed.push({ id: c.id, error: why }); await db.rpc("promo_unsend", { p_claim_id: c.id }); }
  }
  return { sent, failed, skipped };
}
// 後台按「核准」後直接寄（beta-admin 用）
export async function sendApproved(db: Db, mail: Mail, ids: string[], limit: number) {
  const list = await db.rpc("promo_approved", { p_ids: ids, p_limit: limit });
  return sendClaims(db, mail, list.error ? [] : (list.data as Claim[] | null) ?? []);
}

export async function handle(req: Request, db: Db, env: Env, mail: Mail | null): Promise<Response> {
  const secret = env("PROMO_ADMIN_SECRET");
  if (!secret || secret.length < 24 || !same(req.headers.get("x-admin-secret") ?? "", secret)) return out({ error: "forbidden" }, 403);
  if (req.method !== "POST") return out({ error: "method" }, 405);
  const b = (await body(req)) ?? {};

  if (b.action === "cleanup") {
    const r = await db.rpc("promo_cleanup");
    if (r.error) return out({ error: r.error.message }, 500);
    const paths = ((r.data as string[] | null) ?? []).filter(Boolean);
    await db.removeFiles(paths);
    return out({ removed_files: paths.length });
  }
  if (b.action !== "send") return out({ error: "action 要是 send 或 cleanup" }, 400);

  const ids = Array.isArray(b.claim_ids) ? b.claim_ids.filter((x): x is string => typeof x === "string" && UUID.test(x)) : null;
  const limit = Number.isInteger(b.limit) ? Math.min(Math.max(b.limit as number, 1), 200) : 50;
  const list = await db.rpc("promo_approved", { p_ids: ids, p_limit: limit });
  if (list.error) return out({ error: list.error.message }, 500);
  const claims = (list.data as Claim[] | null) ?? [];
  if (b.dry_run === true) return out({ would_send: claims.map((c) => ({ id: c.id, app: c.app })) });

  if (!mail) return out({ error: "缺少 BREVO_API_KEY" }, 500);
  return out(await sendClaims(db, mail, claims));
}
