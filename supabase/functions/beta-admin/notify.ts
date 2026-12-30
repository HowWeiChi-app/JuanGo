// 把處理結果通知對方：回報、課本投稿、分享活動駁回、名稱檢舉共用（67_回報通知.sql）。
// 有開通知的推播，沒有的寄信到帳號或申請時填的信箱。內容由捲字 Adm 帶來，畫面上看到的就是送出去的。
import type { Env } from "../_shared/http.ts";
import type { Db } from "../_shared/db.ts";
import type { Mail } from "../_shared/mail-type.ts";

export type Words = { title: string; body: string };
/** push 推播、mail 寄信、none 沒有手機也沒有信箱或寄不出去、gone 找不到或狀態已經變了 */
export type Sent = "push" | "mail" | "none" | "gone";

/** 檢查要送的內容；不行就回要顯示的錯誤。要在改狀態之前檢查，免得改了卻沒通知 */
export function words(v: unknown): Words | string {
  const n = (v ?? {}) as Record<string, unknown>;
  const title = typeof n.title === "string" ? n.title.trim() : "", body = typeof n.body === "string" ? n.body.trim() : "";
  if (!title || [...title].length > 60) return "標題要 1 到 60 個字。";
  if (!body || [...body].length > 500) return "內容要 1 到 500 個字。";
  if (/[［］]/.test(title + body)) return "通知不能用 ［］，一般括號請改用【】。";
  return { title, body };
}

// 主旨帶上產品名稱，不然只看到「回報處理中」不知道是誰寄的
function letter(app: string, { title, body }: Words) {
  const name = app === "juango" ? "捲字 JuanGo" : app === "lingo" ? "零記" : "HowWeiChi", team = `${name} 團隊`;
  const esc = (s: string) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
  return {
    subject: `【${name}】${title}`,
    text: `您好：\n\n${body}\n\n如有其他問題，可直接回覆此信。\n\n${team}`,
    html: `<div style="font:16px/1.6 -apple-system,'PingFang TC',sans-serif;color:#262421"><p>您好：</p><p>${esc(body).replace(/\n/g, "<br>")}</p><p>如有其他問題，可直接回覆此信。</p><p>${team}</p></div>`,
  };
}

export async function notify(db: Db, env: Env, mail: Mail | null, to: { table: string; id: string; kind: string }, w: Words): Promise<Sent> {
  const r = await db.rpc("admin_report_notify", { p_table: to.table, p_id: to.id, p_kind: to.kind, p_title: w.title, p_body: w.body });
  if (r.error) { console.error("處理結果通知失敗", r.error.message); return "none"; }
  if (r.data === null) return "gone";
  const x = r.data as { how?: "push"; email?: string; app?: string };
  if (x.how) return x.how;
  if (!x.email || !mail) return "none";
  try {
    await mail({ to: x.email, ...letter(x.app ?? "", w), replyTo: env("CONTACT_FROM") || "contact@howweichi.me" });
  } catch { console.error("處理結果通知的信寄不出去"); return "none"; }
  const told = await db.rpc("admin_report_told", { p_table: to.table, p_id: to.id, p_kind: to.kind, p_how: "mail" });
  if (told.error) console.error("處理結果通知的紀錄沒寫進去");
  return "mail";
}
