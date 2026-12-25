// 回報的處理結果，和通知回報的人（56_申請自動化.sql、67_回報通知.sql）。
//   { action: 'report', table?, id, status, notify?: { title, body } } → { ok, sent? }
//   status：pending 重新列為待處理、fixed、wontfix（只有單字回報），working 只通知、狀態還是待處理（一定要帶 notify）
//   sent：push 推播、mail 寄信、none 沒有手機也沒有信箱，或寄不出去（狀態已經改好）
import { type Env, fail, json } from "../_shared/http.ts";
import { BETA_MESSAGES as M } from "../_shared/beta-rules.ts";
import type { Db } from "../_shared/db.ts";
import type { Mail } from "../_shared/mail-type.ts";
import { notify, words } from "./notify.ts";

const WORD = "juango_word_reports";
const OTHERS = new Set(["juango_dev_reports", "contact_messages"]);

export async function report(req: Request, db: Db, env: Env, mail: Mail | null, b: Record<string, unknown>): Promise<Response> {
  const table = b.table === undefined ? WORD : String(b.table), word = table === WORD, status = String(b.status);
  if (!word && !OTHERS.has(table)) return fail(req, "invalid", M.invalid);
  if (word ? !Number.isSafeInteger(b.id) : !["string", "number"].includes(typeof b.id)) return fail(req, "invalid", M.invalid);
  if (!["pending", "working", "fixed", ...(word ? ["wontfix"] : [])].includes(status)) return fail(req, "invalid", M.invalid);

  const working = status === "working", n = b.notify;
  if (working ? !n : n && status === "pending") return fail(req, "invalid", M.invalid);
  const w = n ? words(n) : null;
  if (typeof w === "string") return fail(req, "invalid", w);

  if (!working) {
    const r = word ? await db.rpc("admin_report_status", { p_id: b.id, p_status: status })
      : await db.rpc("admin_report_done", { p_table: table, p_id: String(b.id), p_done: status === "fixed" });
    if (r.error) return fail(req, "server", M.server);
    if (r.data !== "ok") return fail(req, "not_found", M.not_found);
  }
  if (!w) return json(req, { ok: true });

  const sent = await notify(db, env, mail, { table, id: String(b.id), kind: status }, w);
  if (sent === "gone") return fail(req, "not_found", M.not_found);
  // 只通知的動作，沒送到就是失敗
  if (working && sent === "none") return fail(req, "invalid", "通知未送出：回報者未開啟通知，且無法寄送 Email。");
  return json(req, { ok: true, sent });
}
