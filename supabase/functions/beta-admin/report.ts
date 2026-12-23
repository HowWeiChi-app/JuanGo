// 回報的處理結果，和通知回報的人（56_申請自動化.sql、67_回報通知.sql）。
//   { action: 'report', table?, id, status, notify?: { title, body } } → { ok, sent? }
//   status：pending 重新列為待處理、fixed、wontfix（只有單字回報），working 只通知、狀態還是待處理（一定要帶 notify）
//   sent：push 推播、mail 寄信、none 沒有手機也沒有信箱，或寄不出去（狀態已經改好）
import { type Env, fail, json } from "../_shared/http.ts";
import { BETA_MESSAGES as M } from "../_shared/beta-rules.ts";
import type { Db } from "../_shared/db.ts";
import type { Mail } from "../_shared/mail-type.ts";

const WORD = "juango_word_reports";
const OTHERS = new Set(["juango_dev_reports", "contact_messages"]);

// 主旨帶上產品名稱，不然只看到「回報處理中」不知道是誰寄的
function letter(app: string, title: string, words: string) {
  const name = app === "juango" ? "捲字 JuanGo" : app === "lingo" ? "零記" : "HowWeiChi", team = `${name} 團隊`;
  const esc = (s: string) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
  return {
    subject: `【${name}】${title}`,
    text: `您好：\n\n${words}\n\n如有其他問題，可直接回覆此信。\n\n${team}`,
    html: `<div style="font:16px/1.6 -apple-system,'PingFang TC',sans-serif;color:#262421"><p>您好：</p><p>${esc(words).replace(/\n/g, "<br>")}</p><p>如有其他問題，可直接回覆此信。</p><p>${team}</p></div>`,
  };
}

export async function report(req: Request, db: Db, env: Env, mail: Mail | null, b: Record<string, unknown>): Promise<Response> {
  const table = b.table === undefined ? WORD : String(b.table), word = table === WORD, status = String(b.status);
  if (!word && !OTHERS.has(table)) return fail(req, "invalid", M.invalid);
  if (word ? !Number.isSafeInteger(b.id) : !["string", "number"].includes(typeof b.id)) return fail(req, "invalid", M.invalid);
  if (!["pending", "working", "fixed", ...(word ? ["wontfix"] : [])].includes(status)) return fail(req, "invalid", M.invalid);

  const working = status === "working", n = b.notify as Record<string, unknown> | undefined;
  const title = typeof n?.title === "string" ? n.title.trim() : "", words = typeof n?.body === "string" ? n.body.trim() : "";
  if (working ? !n : n && status === "pending") return fail(req, "invalid", M.invalid);
  // 先檢查完再改狀態，免得改了卻沒通知
  if (n) {
    if (!title || [...title].length > 60) return fail(req, "invalid", "標題要 1 到 60 個字。");
    if (!words || [...words].length > 500) return fail(req, "invalid", "內容要 1 到 500 個字。");
    if (/[［］]/.test(title + words)) return fail(req, "invalid", "通知不能用 ［］，一般括號請改用【】。");
  }

  if (!working) {
    const r = word ? await db.rpc("admin_report_status", { p_id: b.id, p_status: status })
      : await db.rpc("admin_report_done", { p_table: table, p_id: String(b.id), p_done: status === "fixed" });
    if (r.error) return fail(req, "server", M.server);
    if (r.data !== "ok") return fail(req, "not_found", M.not_found);
  }
  if (!n) return json(req, { ok: true });

  const id = String(b.id);
  let sent = "none";
  const r = await db.rpc("admin_report_notify", { p_table: table, p_id: id, p_kind: status, p_title: title, p_body: words });
  if (!r.error && r.data === null) return fail(req, "not_found", M.not_found);
  const to = r.error ? {} : r.data as { how?: string; email?: string; app?: string };
  if (to.how) sent = to.how;
  else if (to.email && mail) {
    try {
      await mail({ to: to.email, ...letter(to.app ?? "", title, words), replyTo: env("CONTACT_FROM") || "contact@howweichi.me" });
      sent = "mail";
      const told = await db.rpc("admin_report_told", { p_table: table, p_id: id, p_kind: status, p_how: "mail" });
      if (told.error) console.error("回報通知的紀錄沒寫進去");
    } catch { console.error("回報通知的信寄不出去"); }
  }
  // 只通知的動作，沒送到就是失敗
  if (working && sent === "none") return fail(req, "invalid", "通知未送出：回報者未開啟通知，且無法寄送 Email。");
  return json(req, { ok: true, sent });
}
