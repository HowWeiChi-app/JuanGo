// 後台「活動」分頁：設定活動徽章（59_活動徽章.sql）。handler.ts 驗過後台密碼才會走到這裡。
// 圖層會原封不動送到每一支手機，所以這裡逐項檢查格式；App 端看不懂的也會略過。
import { fail, json } from "../_shared/http.ts";
import { BETA_MESSAGES as M } from "../_shared/beta-rules.ts";
import type { Db } from "../_shared/db.ts";

export const EVENTS = new Set(["events", "event_save", "event_test", "event_release", "event_stop", "event_resume", "event_delete", "event_count"]);
const YEAR = 366 * 86_400_000;
const HEX = /^#[0-9a-f]{6}$/i, DAY = /^\d{4}-\d{2}-\d{2}$/;
const len = (s: string) => [...s].length;   // 資料庫算的是字，表情符號算一個

/** 路徑只有絕對座標的 M L C Z，參數個數要對，座標在畫布附近 */
export function goodPath(d: unknown): boolean {
  if (typeof d !== "string" || d.length > 4000 || !/^M/.test(d) || !/^[MLCZ\d. -]+$/.test(d)) return false;
  return (d.match(/[MLCZ][^MLCZ]*/g) ?? []).every((part) => {
    const v = part.slice(1).split(" ").filter(Boolean);
    return v.length === { M: 2, L: 2, C: 6, Z: 0 }[part[0]] && v.every((x) => /^-?\d+(\.\d+)?$/.test(x) && Math.abs(Number(x)) <= 200);
  });
}
const goodLayer = (l: unknown) => Array.isArray(l) && l.length === 4 && goodPath(l[3]) && typeof l[2] === "number" && l[2] >= 0 && l[2] <= 20 &&
  [l[0], l[1]].every((c) => typeof c === "string" && (c === "" || c === "m" || c === "l" || c === "d" || HEX.test(c))) && (l[0] !== "" || l[1] !== "");

/** 台灣的日期 → 那天 0 點；不存在的日期回 null（2 月 30 日） */
const midnight = (v: unknown): number | null => {
  if (typeof v !== "string" || !DAY.test(v)) return null;
  const t = Date.parse(`${v}T00:00:00+08:00`);
  return Number.isNaN(t) || new Date(t + 8 * 3_600_000).toISOString().slice(0, 10) !== v ? null : t;
};

/** 表單 → 要存的一列；不對就回要告訴使用者的話 */
export function parseEvent(b: Record<string, unknown>): Record<string, unknown> | string {
  const text = (v: unknown) => typeof v === "string" ? v.trim() : "";
  const title = text(b.title), note = text(b.note), back = text(b.back);
  if (!title || len(title) > 12) return "徽章名稱要 1 到 12 個字。";
  if (!note || len(note) > 40) return "徽章說明要 1 到 40 個字。";
  if (len(back) > 4) return "背面文字最多 4 個字。";
  if (typeof b.color !== "string" || !HEX.test(b.color)) return "底色格式錯誤。";
  if (!Number.isInteger(b.look) || (b.look as number) < 1 || (b.look as number) > 5) return "請選外框。";
  if (!Array.isArray(b.art) || !b.art.length || b.art.length > 120 || !b.art.every(goodLayer)) return "圖案格式錯誤，請重新選擇。";
  if (typeof b.need !== "string" || !["any", "practice", "battle", "login"].includes(b.need)) return "請選條件。";
  const times = b.need === "login" ? 1 : b.times;
  if (!Number.isInteger(times) || (times as number) < 1 || (times as number) > 1000) return "次數要 1 到 1000。";
  const from = midnight(b.from), to = midnight(b.to);
  if (from === null || to === null) return "請填完整的開始和結束日期。";
  if (to < from) return "結束日期不能比開始日期早。";
  let party: Record<string, unknown> | null = null;
  if (b.party != null) {
    const p = b.party as Record<string, unknown>, head = text(p.title), sub = text(p.sub);
    if (!head || len(head) > 20) return "慶祝標題要 1 到 20 個字。";
    if (len(sub) > 80 || sub.split("\n").length > 4) return "慶祝內容最多 80 個字、4 行。";
    if (!Array.isArray(p.confetti) || !p.confetti.length || p.confetti.length > 6 || !p.confetti.every((c) => typeof c === "string" && HEX.test(c))) return "彩帶要選 1 到 6 種顏色。";
    if (!["pop", "drop", "rise"].includes(p.enter as string)) return "請選登場方式。";
    if (!Number.isInteger(p.turns) || (p.turns as number) < 0 || (p.turns as number) > 3) return "轉圈要 0 到 3 圈。";
    party = { title: head, sub, confetti: p.confetti, enter: p.enter, turns: p.turns };
  }
  const form = b.form && typeof b.form === "object" && JSON.stringify(b.form).length < 1000 ? b.form : {};
  return { title, note, back, look: b.look, color: b.color, art: b.art, party, form, need: b.need, times,
    from_at: new Date(from).toISOString(), to_at: new Date(to + 86_400_000).toISOString() };   // 結束那天也算
}

export async function events(req: Request, db: Db, b: Record<string, unknown>): Promise<Response> {
  if (b.action === "events") {
    const r = await db.rpc("admin_badge_list");
    return r.error || !r.data ? fail(req, "server", M.server) : json(req, { ok: true, items: r.data });
  }
  const isNew = b.action === "event_save" && b.id == null;
  if (!isNew && !Number.isSafeInteger(b.id)) return fail(req, "not_found", "找不到這個活動。");
  if (b.action === "event_save") {
    const row = parseEvent(b);
    if (typeof row === "string") return fail(req, "invalid", row);
    const r = await db.rpc("admin_badge_save", { p_id: isNew ? null : b.id, p: row });
    if (r.error) return fail(req, "server", M.server);
    return r.data ? json(req, { ok: true, id: r.data }) : fail(req, "not_found", "找不到這個活動，可能已刪除。");
  }
  if (b.action === "event_count") {
    const r = await db.rpc("admin_badge_count", { p_id: b.id });
    return r.error ? fail(req, "server", M.server) : json(req, { ok: true, count: r.data });
  }
  let args: Record<string, unknown> = { p_id: b.id };
  if (b.action === "event_release") {
    const at = b.at == null ? null : typeof b.at === "string" ? Date.parse(b.at) : NaN;
    if (at !== null && !(at > Date.now() && at < Date.now() + YEAR)) return fail(req, "invalid", "預約時間必須晚於現在，且在一年之內。");
    args = { p_id: b.id, p_at: at === null ? null : new Date(at).toISOString() };
  }
  const r = await db.rpc(`admin_badge_${(b.action as string).slice(6)}`, args);
  if (r.error) return fail(req, "server", M.server);
  if (r.data === "unseen") return fail(req, "invalid", "尚未有開發帳號的手機確認這枚徽章，請先在手機上確認。");
  if (r.data === "late") return fail(req, "invalid", "發送時間晚於活動結束日期，使用者將無法取得。請調整日期或發送時間。");
  return r.data === "ok" ? json(req, { ok: true }) : fail(req, "invalid", "活動狀態已變更，請重新整理。");
}
