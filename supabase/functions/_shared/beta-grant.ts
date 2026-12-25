// 開捲字測試版 Pro：後台按鈕（beta-admin）和自動處理（auto-review）共用。
// 到期日由資料庫決定（56_申請自動化.sql），重試用同一個，RevenueCat 重送也不會變長。不依賴 Deno，node 也能測。
import type { Env } from "./http.ts";
import type { Db } from "./db.ts";
import type { Mail } from "./mail-type.ts";

export const ENTITLEMENT = "juango_pro";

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

// RevenueCat 送 promotional entitlement，再寫進資料庫並標記。回傳資料庫的那一列；失敗回 null 和是哪一步
export async function grantPro(db: Db, env: Env, fetcher: typeof fetch, g: { id: string; user_id: string; expires_at: string }): Promise<{ row: Record<string, unknown> | null; at?: "revenuecat" | "server" }> {
  // 貼到 Secrets 時常多帶空白、換行或引號
  const key = (env("REVENUECAT_SECRET_KEY") ?? "").trim().replace(/^["']+|["']+$/g, "");
  if (!/^[A-Za-z0-9_-]+$/.test(key)) {
    // 送出去只會得到看不懂的 TypeError。只記長相，不記金鑰本身
    console.error(`REVENUECAT_SECRET_KEY 內容不對：${key.startsWith("sk_") ? "" : "不是 "}sk_ 開頭，長度 ${key.length}，含空白、換行、星號或其他符號`);
    return { row: null, at: "revenuecat" };
  }
  try {
    const url = `https://api.revenuecat.com/v1/subscribers/${encodeURIComponent(g.user_id)}`, headers = { Authorization: `Bearer ${key}`, "Content-Type": "application/json" };
    const send = () => fetcher(`${url}/entitlements/${ENTITLEMENT}/promotional`, { method: "POST", headers, body: JSON.stringify({ end_time_ms: Date.parse(g.expires_at) }) });
    let res = await send();
    // 404：有捲字帳號，但 RevenueCat 還沒有這個人。查詢一次就會建立，再送
    if (res.status === 404 && (await fetcher(url, { headers })).ok) res = await send();
    if (!res.ok) {
      // 只記代碼和說明，回覆裡沒有 Email；之後看 log 才知道是金鑰、帳號還是對方的問題
      const e = await res.json().catch(() => null) as { code?: unknown; message?: unknown } | null;
      console.error("RevenueCat", res.status, e?.code ?? "", String(e?.message ?? "").slice(0, 200));
      return { row: null, at: "revenuecat" };
    }
  } catch (e) {
    console.error("RevenueCat 連不上", e instanceof Error ? e.name : "");
    return { row: null, at: "revenuecat" };
  }
  const marked = await db.rpc("beta_mark_granted", { p_id: g.id, p_user: g.user_id, p_expires: g.expires_at });
  return marked.error || !marked.data ? { row: null, at: "server" } : { row: marked.data as Record<string, unknown> };
}

// 寄「開好了」。先在資料庫記下來再寄，寄失敗清掉：同一封不會寄兩次。回傳有沒有寄出
export async function mailGranted(db: Db, mail: Mail | null, a: { id: string; email: string; nickname: string }): Promise<boolean> {
  if (!mail) return false;
  const took = await db.rpc("beta_mail_take", { p_id: a.id });
  if (took.error || took.data !== true) return false;
  try { await mail({ to: a.email, ...email(a.nickname) }); return true; } catch {
    await db.rpc("beta_mail_undo", { p_id: a.id });
    return false;
  }
}
