// POST beta-admin：官網測試版後台（本機）。Header 要帶 x-admin-key: <BETA_ADMIN_KEY>。
//   { action: 'list' }        → { rows: [{ id, app, email, nickname, os, source, created_at, pro_granted_at }] }，新的在前
//   { action: 'grant', id }   → { ok: true, row, mailed }：一鍵開捲字 Pro
//     1. 用申請的 Email 找捲字帳號（auth.users），沒登入過 → no_account
//     2. RevenueCat 送 promotional entitlement juango_pro 三個月（app user id = Supabase user id），失敗 → revenuecat，什麼都不改
//     3. 寫進 entitlements（App 現在看這張表）、標記 pro_granted_at
//     4. 寄信通知（Brevo；寄不出去不影響已開好的 Pro，mailed 是 false）
//     已經開過的再按一次：直接回傳那一列，不會重複送。
//     零記的申請不能開（零記沒有捲字 Pro）→ invalid。
//   { action: 'ignore', id, ignored } → { ok, row }：忽略（重複、測試或垃圾申請）或取消忽略；忽略的不能寄信、不能開 Pro
//   { action: 'mark_sent', id } → { ok, row, mailed: false }：只標記 Android「已經手動寄過 Play 信」，不寄信（play_invited_at）
//   { action: 'sync_pro' } → { ok, updated }：把 entitlements 裡已有有效 juango_pro 的申請補上 pro_granted_at，不寄信
//   { action: 'invite', id, collab? } → { ok: true, row, mailed }：寄 Android 封測邀請信（回信帶 replyTo）
//     開發者要先在 Play Console 把這個 Email 加進捲字的封測名單，再按這個。API 只能管 Google 群組、不能加個人 Email，所以加名單是手動的。
//     只接受 Android 的捲字申請 → invalid。寄信失敗 → mail，不記錄、可以再按。
//     已經寄過的再按一次：直接回傳那一列，不會重複寄（play_invited_at 只記第一次）。
//     collab: true 才會附上「想跟您合作」那一段（每次寄信各自決定，預設不附）。
// 錯誤：{ error, message }，error 是 unauthorized、not_found、no_account、revenuecat、config、rate、invalid、mail、server。
// 審核（56_申請自動化.sql）：
//   { action: 'reviews' } → { ok, books, names, promo }：課本投稿、名稱掃描、社群活動，待處理的在前
//   { action: 'book', id, approve, note? }、{ action: 'name', text, bad } → { ok, message }
//   { action: 'report', table?, id, status: 'pending' | 'fixed' | 'wontfix' } → { ok }：單字回報；問題回報和聯絡表單沒有 wontfix
//   { action: 'promo', id, approve, note? } → { ok, status, mailed }：核准就直接寄啟用信；沒寄出去可以再按一次
//   { action: 'promo_proof', id } → { ok, url }：截圖，網址 5 分鐘內有效
// 推播公告（58_後台公告.sql）：
//   { action: 'announces' } → { ok, items, reach, versions }：最近 50 則、現在會送到幾支手機、各版本幾支
//   { action: 'announce', title, body, url?, platform? } → { ok, id }：新公告，一律先發給開發帳號
//   { action: 'announce_again', id }、{ action: 'announce_cancel', id } → { ok }：再發給自己、取消預約
//   { action: 'announce_all', id, at?, versions? } → { ok }：發給所有人；自己的手機真的收到過才行。at 是預約時間（ISO），
//     versions 只發給這些版本，例如 ['ios 1.1.0 (14)']
// 活動徽章（59_活動徽章.sql，程式在 events.ts）：
//   { action: 'events' } → { ok, items }
//   { action: 'event_save', id?, title, note, back, look, color, art, party, form, need, times, from, to } → { ok, id }：from、to 是台灣日期，結束那天也算
//   { action: 'event_test' | 'event_stop' | 'event_resume' | 'event_delete', id } → { ok }；{ action: 'event_release', id, at? } → { ok }
//   { action: 'event_count', id } → { ok, count }：現在符合條件的人數
// 同一個 IP 每小時最多 30 次（擋猜密碼）；審核、公告和活動另外算，每小時 300 次。
import { body, clientIp, cors, type Env, fail, json, sameSecret, sha256 } from "../_shared/http.ts";
import { BETA_MESSAGES as M } from "../_shared/beta-rules.ts";
import type { Db } from "../_shared/db.ts";
import type { Mail } from "../_shared/mail-type.ts";
import { addMonths, email, ENTITLEMENT, grantPro, mailGranted, PRO_MONTHS } from "../_shared/beta-grant.ts";
import { sendApproved } from "../promo-send/handler.ts";
import { EVENTS, events } from "./events.ts";
export { addMonths, email, ENTITLEMENT, PRO_MONTHS };

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
type Row = { id: string; app?: string; email: string; nickname: string; os: string; source: string; created_at: string; pro_granted_at: string | null; play_invited_at?: string | null; ignored_at?: string | null };
type Lookup = Row & { user_id: string | null };

// Android 封測邀請信。內容照開發者給的範本；collab 那一段是合作邀請，只有勾選才附
export const PLAY_LINK = "https://play.google.com/apps/testing/me.howweichi.juango";
export const IG_URL = "https://www.instagram.com/howweichi.co";
export function playEmail(nickname: string, to: string, collab = false) {
  const steps = [
    `用手機打開這個連結：${PLAY_LINK}`,
    "按「成為測試人員」",
    "再點頁面上的 Google Play 連結，下載安裝捲字 JuanGo",
  ];
  const notes = [
    `手機上 Play 商店登入的帳號，要是 ${to}，不然會看不到 App`,
    "如果剛加入時 Play 商店還找不到 App，等幾分鐘再試一次就好",
  ];
  const collabText = "另外，我們誠摯希望能與您合作。若您有意願，歡迎回覆這封信告訴我們；我們不會向您收取任何費用，目標只是為學習者打造更完善的英文學習系統。感謝您的支持與協助。";
  const text = `${nickname} 你好：

謝謝你申請捲字 JuanGo 的 Android 測試版！我們已經把你的 Email（${to}）加進測試名單了，照下面幾步就能開始用：

${steps.join("\n")}

要注意的地方：

${notes.join("\n")}
${collab ? `${collabText}\n` : ""}
用起來有任何問題或建議，都可以直接回這封信，或私訊 IG @howweichi.co（${IG_URL}）跟我說。你的回饋對我們很重要！

謝謝你～

捲字 JuanGo 團隊`;
  const esc = (s: string) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
  const li = (xs: string[]) => `<ol>${xs.map((x) => `<li>${esc(x)}</li>`).join("")}</ol>`;
  const html = `<div style="font:16px/1.6 -apple-system,'PingFang TC',sans-serif;color:#262421">
<p>${esc(nickname)} 你好：</p>
<p>謝謝你申請捲字 JuanGo 的 Android 測試版！我們已經把你的 Email（${esc(to)}）加進測試名單了，照下面幾步就能開始用：</p>
${li(steps)}
<p>要注意的地方：</p>
${li(notes)}
${collab ? `<p>${esc(collabText)}</p>` : ""}
<p>用起來有任何問題或建議，都可以直接回這封信，或私訊 IG <a href="${IG_URL}">@howweichi.co</a> 跟我說。你的回饋對我們很重要！</p>
<p>謝謝你～</p>
<p>捲字 JuanGo 團隊</p></div>`;
  return { subject: "捲字 JuanGo Android 測試版：你的 Email 已加入測試名單", text, html };
}

// 寄 Android 封測邀請信：先寄信，寄成功才記錄 play_invited_at；寄不出去就不記，可以再按
export async function invite(req: Request, db: Db, env: Env, mail: Mail | null, b: Record<string, unknown>): Promise<Response> {
  if (typeof b.id !== "string" || !UUID.test(b.id)) return fail(req, "not_found", M.not_found);
  const found = await db.rpc("beta_grant_lookup", { p_id: b.id });
  if (found.error) return fail(req, "server", M.server);
  const a = found.data as Lookup | null;
  if (!a) return fail(req, "not_found", M.not_found);
  const { user_id: _, ...row } = a;
  if (row.ignored_at) return fail(req, "invalid", "這筆申請已忽略，要先取消忽略才能寄信。");
  if (row.app && row.app !== "juango") return fail(req, "invalid", "零記的申請不寄捲字的 Play 封測信。");
  if (row.os !== "android") return fail(req, "invalid", "只有 Android 的申請才寄 Play 封測信。");
  if (row.play_invited_at) return json(req, { ok: true, row, mailed: false, already: true });
  if (!mail) return fail(req, "config", "後端還沒設定好：缺少 BREVO_API_KEY，寄不出邀請信。");

  // 回覆要回到收信的地方（範本寫「直接回這封信」）。寄件人仍是 no-reply，所以用 replyTo
  const replyTo = env("CONTACT_FROM") || "contact@howweichi.me";
  try {
    await mail({ to: row.email, ...playEmail(row.nickname, row.email, b.collab === true), replyTo });
  } catch {
    return fail(req, "mail", "邀請信寄不出去，這次沒有記錄，可以再按一次。");
  }
  const marked = await db.rpc("beta_mark_invited", { p_id: row.id });
  if (marked.error || !marked.data) {
    // 信已經寄出去了，記錄失敗：講清楚，不要讓人直接再按一次（會重寄）
    return fail(req, "server", "邀請信已經寄出，但沒有記錄成功，請先查 play_invited_at，不要直接再按。");
  }
  return json(req, { ok: true, row: marked.data as Row, mailed: true });
}

// 後台整理：忽略／取消忽略、標記「已經手動寄過 Play 信」（不寄信）、同步 Pro（把 entitlements 裡已有的 juango_pro 補回 pro_granted_at）
export async function manage(req: Request, db: Db, b: Record<string, unknown>): Promise<Response> {
  if (b.action === "sync_pro") {
    const r = await db.rpc("beta_sync_pro");
    if (r.error) return fail(req, "server", M.server);
    return json(req, { ok: true, updated: Number(r.data) || 0 });
  }
  if (typeof b.id !== "string" || !UUID.test(b.id)) return fail(req, "not_found", M.not_found);
  if (b.action === "ignore") {
    const r = await db.rpc("beta_set_ignored", { p_id: b.id, p_ignored: b.ignored === true });
    if (r.error) return fail(req, "server", M.server);
    if (!r.data) return fail(req, "not_found", M.not_found);
    return json(req, { ok: true, row: r.data as Row });
  }
  const r = await db.rpc("beta_mark_invited", { p_id: b.id });
  if (r.error) return fail(req, "server", M.server);
  if (!r.data) return fail(req, "invalid", "只有 Android 的捲字申請才能標記已寄 Play 信。");
  return json(req, { ok: true, row: r.data as Row, mailed: false });
}

const REVIEW = new Set(["reviews", "book", "name", "report", "promo", "promo_proof", "rank_lock"]);
async function reviews(req: Request, db: Db, mail: Mail | null, b: Record<string, unknown>): Promise<Response> {
  if (b.action === "reviews") {
    const r = await db.rpc("admin_review_list");
    return r.error || !r.data ? fail(req, "server", M.server) : json(req, { ok: true, ...(r.data as object) });
  }
  const note = typeof b.note === "string" ? b.note.trim().slice(0, 200) : "";
  if (b.action === "name") {
    if (typeof b.text !== "string" || !b.text || typeof b.bad !== "boolean") return fail(req, "invalid", M.invalid);
    const r = await db.rpc("admin_name_decide", { p_text: b.text, p_bad: b.bad });
    return r.error ? fail(req, "server", M.server) : json(req, { ok: true, message: r.data });
  }
  if (b.action === "report") {   // 單字回報的處理結果
    if (b.table === "juango_dev_reports" || b.table === "contact_messages") {   // 這兩種只有「已處理」
      if (!["string", "number"].includes(typeof b.id) || !["pending", "fixed"].includes(b.status as string)) return fail(req, "invalid", M.invalid);
      const r = await db.rpc("admin_report_done", { p_table: b.table, p_id: String(b.id), p_done: b.status === "fixed" });
      if (r.error) return fail(req, "server", M.server);
      return r.data === "ok" ? json(req, { ok: true }) : fail(req, "not_found", M.not_found);
    }
    if (!Number.isSafeInteger(b.id) || !["pending", "fixed", "wontfix"].includes(b.status as string)) return fail(req, "invalid", M.invalid);
    const r = await db.rpc("admin_report_status", { p_id: b.id, p_status: b.status });
    if (r.error) return fail(req, "server", M.server);
    return r.data === "ok" ? json(req, { ok: true }) : fail(req, "not_found", M.not_found);
  }
  if (b.action === "rank_lock") {   // 封／解封排位賽（62_排位管理.sql）。id 是後台看到的使用者 ID
    if (typeof b.pid !== "string" || !/^[0-9a-z]{1,40}$/i.test(b.pid) || typeof b.locked !== "boolean") return fail(req, "invalid", M.invalid);
    const reason = typeof b.reason === "string" ? b.reason.trim().slice(0, 100) : "";
    const r = await db.rpc("admin_rank_lock", { p_pid: b.pid, p_lock: b.locked, p_reason: reason || null });
    if (r.error) return fail(req, "server", M.server);
    return r.data === "ok" ? json(req, { ok: true }) : fail(req, "not_found", M.not_found);
  }
  if (b.action === "book") {
    if (!Number.isSafeInteger(b.id) || typeof b.approve !== "boolean") return fail(req, "invalid", M.invalid);
    const r = await db.rpc("admin_book_decide", { p_id: b.id, p_ok: b.approve, p_note: note });
    return r.error ? fail(req, "server", M.server) : json(req, { ok: true, message: r.data });
  }
  if (typeof b.id !== "string" || !UUID.test(b.id)) return fail(req, "not_found", M.not_found);
  if (b.action === "promo_proof") {
    const r = await db.rpc("admin_promo_proof", { p_id: b.id });
    const url = typeof r.data === "string" ? await db.signedView?.("promo-proofs", r.data, 300) : null;
    return url ? json(req, { ok: true, url }) : fail(req, "not_found", "沒有截圖，或截圖打不開。");
  }
  if (typeof b.approve !== "boolean") return fail(req, "invalid", M.invalid);
  const r = await db.rpc("admin_promo_decide", { p_id: b.id, p_ok: b.approve, p_note: note });
  if (r.error) return fail(req, "server", M.server);
  if (!r.data) return fail(req, "invalid", "這筆已經處理過了，請重新整理。");
  const sent = b.approve && mail ? await sendApproved(db, mail, [b.id], 1) : null;
  return json(req, { ok: true, status: sent?.sent.length ? "sent" : r.data, mailed: !!sent?.sent.length });
}

const ANNOUNCE = new Set(["announces", "announce", "announce_again", "announce_cancel", "announce_all"]);
const YEAR = 366 * 86_400_000;
async function announces(req: Request, db: Db, b: Record<string, unknown>): Promise<Response> {
  if (b.action === "announces") {
    const r = await db.rpc("admin_announce_list");
    return r.error || !r.data ? fail(req, "server", M.server) : json(req, { ok: true, ...(r.data as object) });
  }
  if (b.action === "announce") {
    const text = (v: unknown) => typeof v === "string" ? v.trim() : "";
    const title = text(b.title), words = text(b.body), url = text(b.url), platform = b.platform ?? "all";
    // 資料庫算的是字，不是 UTF-16 單位：表情符號算一個
    if (!title || [...title].length > 60) return fail(req, "invalid", "標題要 1 到 60 個字。");
    if (!words || [...words].length > 500) return fail(req, "invalid", "內容要 1 到 500 個字。");
    if (url && !(url.startsWith("https://") && URL.canParse(url))) return fail(req, "invalid", "網址要以 https:// 開頭。");
    if (platform !== "all" && platform !== "ios" && platform !== "android") return fail(req, "invalid", M.invalid);
    const r = await db.rpc("admin_announce_create", { p_title: title, p_body: words, p_url: url || null, p_platform: platform });
    if (!r.error && r.data == null) return fail(req, "invalid", "［］裡的欄位不存在，請用上面的按鈕插入；一般括號請改用【】。");
    return r.error ? fail(req, "server", M.server) : json(req, { ok: true, id: r.data });
  }
  if (!Number.isSafeInteger(b.id)) return fail(req, "not_found", "找不到這則公告。");
  let r;
  if (b.action === "announce_all") {
    const at = b.at == null ? null : typeof b.at === "string" ? Date.parse(b.at) : NaN;
    if (at !== null && !(at > Date.now() && at < Date.now() + YEAR)) return fail(req, "invalid", "預約時間要在現在之後、一年之內。");
    // 選了版本卻是空的或看不懂，不能當成「全部」
    const v = b.versions ?? null;
    if (v !== null && !(Array.isArray(v) && v.length && v.length <= 50 && v.every((x) => typeof x === "string" && /^(ios|android) ([0-9.]{1,19} \([0-9]{1,8}\)|\?)$/.test(x)))) return fail(req, "invalid", "請選至少一個版本。");
    r = await db.rpc("admin_announce_release", { p_id: b.id, p_at: at === null ? null : new Date(at).toISOString(), p_versions: v });
  } else r = await db.rpc(b.action === "announce_again" ? "admin_announce_again" : "admin_announce_cancel", { p_id: b.id });
  if (r.error) return fail(req, "server", M.server);
  if (r.data === "unseen") return fail(req, "invalid", "還沒有任何開發帳號的手機收到這則，請先確認自己收得到。");
  return r.data === "ok" ? json(req, { ok: true }) : fail(req, "invalid", "這則公告的狀態已經變了，請重新整理。");
}

export async function handle(req: Request, db: Db, env: Env, mail: Mail | null, fetcher: typeof fetch = fetch): Promise<Response> {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors(req) });
  if (req.method !== "POST") return fail(req, "invalid", M.invalid);

  const secret = env("BETA_ADMIN_KEY");
  if (!secret) return fail(req, "config", "後端還沒設定好：缺少 BETA_ADMIN_KEY，請看 supabase/functions/README.md。");
  if (secret.length < 16) return fail(req, "config", `後端還沒設定好：BETA_ADMIN_KEY 太短（現在 ${secret.length} 個字元，至少要 16 個），請重新設定。`);

  const b = await body(req);
  const review = REVIEW.has(String(b?.action)), announce = ANNOUNCE.has(String(b?.action)), event = EVENTS.has(String(b?.action));
  const hit = await db.rpc("beta_rate_hit", { p_ip_hash: await sha256((env("PROMO_IP_SALT") ?? "") + clientIp(req)), ...(review || announce || event ? { p_kind: "admin-review", p_limit: 300 } : { p_kind: "admin", p_limit: 30 }) });
  if (hit.error) return fail(req, "server", M.server);
  if (hit.data !== true) return fail(req, "rate", M.rate);

  if (!sameSecret(req.headers.get("x-admin-key") ?? "", secret)) return fail(req, "unauthorized", M.unauthorized);
  if (!b) return fail(req, "invalid", M.invalid);
  if (review) return reviews(req, db, mail, b);
  if (announce) return announces(req, db, b);
  if (event) return events(req, db, b);

  if (b.action === "list") {
    const r = await db.rpc("beta_list");
    if (r.error) return fail(req, "server", M.server);
    return json(req, { rows: (r.data as Row[] | null) ?? [] });
  }
  if (b.action === "invite") return invite(req, db, env, mail, b);
  if (b.action === "ignore" || b.action === "mark_sent" || b.action === "sync_pro") return manage(req, db, b);
  if (b.action !== "grant") return fail(req, "invalid", M.invalid);

  if (typeof b.id !== "string" || !UUID.test(b.id)) return fail(req, "not_found", M.not_found);
  const found = await db.rpc("beta_grant_lookup", { p_id: b.id });
  if (found.error) return fail(req, "server", M.server);
  const a = found.data as Lookup | null;
  if (!a) return fail(req, "not_found", M.not_found);
  const { user_id, ...row } = a;
  if (row.ignored_at) return fail(req, "invalid", "這筆申請已忽略，要先取消忽略才能開 Pro。");
  if (row.app && row.app !== "juango") return fail(req, "invalid", M.no_pro);
  if (row.pro_granted_at) return json(req, { ok: true, row, mailed: false, already: true });
  if (!user_id) return fail(req, "no_account", M.no_account);

  const rcKey = env("REVENUECAT_SECRET_KEY");
  if (!rcKey) return fail(req, "config", "後端還沒設定好：缺少 REVENUECAT_SECRET_KEY，請看 supabase/functions/README.md。");
  // 自動處理也可能正在開同一筆：先佔住，到期日也由資料庫記下
  const claim = await db.rpc("beta_manual_claim", { p_id: row.id, p_expires: new Date(addMonths(Date.now(), PRO_MONTHS)).toISOString() });
  if (claim.error) return fail(req, "server", M.server);
  if (typeof claim.data !== "string") return fail(req, "invalid", "這筆正在開通，請過幾分鐘再重新整理。");
  const done = await grantPro(db, env, fetcher, { id: row.id, user_id, expires_at: claim.data });
  if (!done.row) {
    await db.rpc("beta_try_done", { p_id: row.id });
    return fail(req, done.at!, M[done.at!]);
  }
  const out = done.row as Row;
  const mailed = await mailGranted(db, mail, out);   // 信寄不出去只回報，Pro 已經開好
  return json(req, { ok: true, row: out, mailed });
}
