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
//     設了 PLAY_GROUP（測試用的 Google 群組）就不用加名單：信裡請對方自己加入群組，auto-review 也會自動寄。
//     collab: true 才會附上「想跟您合作」那一段（每次寄信各自決定，預設不附）。
// 錯誤：{ error, message }，error 是 unauthorized、not_found、no_account、revenuecat、config、rate、invalid、mail、server。
// 審核（56_申請自動化.sql）：
//   { action: 'reviews' } → { ok, books, names, promo }：課本投稿、名稱掃描、社群活動，待處理的在前
//   { action: 'book', id, approve, note? }、{ action: 'name', text, bad } → { ok, message }
//   { action: 'report', … }：回報的處理結果和通知，寫在 report.ts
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
// 成員帳號（66_後台帳號.sql，程式在 accounts.ts）；成員能做的動作看他的權限（_shared/admin-auth.ts 的 PERMS）。
// 系統設定（68_後台設定.sql，只有管理員）：
//   { action: 'settings' } → { ok, settings: { key: { value, def, min, max } } }；{ action: 'setting_save', key, value } → 同上
// Claude API 餘額（69_AI餘額.sql，只有管理員）：{ action: 'ai_credit' } → { ok, credit }；
//   { action: 'ai_credit_set', micros, add } → 同上：add 是加一筆儲值，不然就把餘額改成 micros（微美元）
// 同一個 IP（成員照帳號算）每小時最多 30 次（擋猜密碼）；審核、公告、活動、帳號和設定另外算，每小時 300 次。
import { body, cors, type Env, fail, json } from "../_shared/http.ts";
import { can, type Who, whoIs } from "../_shared/admin-auth.ts";
import { ACCOUNTS, accounts, login } from "./accounts.ts";
import { BETA_MESSAGES as M } from "../_shared/beta-rules.ts";
import type { Db } from "../_shared/db.ts";
import type { Mail } from "../_shared/mail-type.ts";
import { addMonths, email, ENTITLEMENT, grantPro, mailGranted, PRO_MONTHS } from "../_shared/beta-grant.ts";
import { sendApproved } from "../promo-send/handler.ts";
import { EVENTS, events } from "./events.ts";
import { report } from "./report.ts";
import { notify, type Words, words } from "./notify.ts";
import { groupUrl, IG_URL, PLAY_LINK, playEmail } from "../_shared/play-mail.ts";
export { addMonths, email, ENTITLEMENT, IG_URL, PLAY_LINK, playEmail, PRO_MONTHS };

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
type Row = { id: string; app?: string; email: string; nickname: string; os: string; source: string; created_at: string; pro_granted_at: string | null; play_invited_at?: string | null; ignored_at?: string | null };
type Lookup = Row & { user_id: string | null };

// 寄 Android 封測邀請信：先寄信，寄成功才記錄 play_invited_at；寄不出去就不記，可以再按
export async function invite(req: Request, db: Db, env: Env, mail: Mail | null, b: Record<string, unknown>): Promise<Response> {
  if (typeof b.id !== "string" || !UUID.test(b.id)) return fail(req, "not_found", M.not_found);
  const found = await db.rpc("beta_grant_lookup", { p_id: b.id });
  if (found.error) return fail(req, "server", M.server);
  const a = found.data as Lookup | null;
  if (!a) return fail(req, "not_found", M.not_found);
  const { user_id: _, ...row } = a;
  if (row.ignored_at) return fail(req, "invalid", "這筆申請已略過，請先取消略過再寄信。");
  if (row.app && row.app !== "juango") return fail(req, "invalid", "零記的申請無法寄送捲字安裝信。");
  if (row.os !== "android") return fail(req, "invalid", "僅 Android 申請可寄送安裝信。");
  if (row.play_invited_at) return json(req, { ok: true, row, mailed: false, already: true });
  if (!mail) return fail(req, "config", "伺服器設定不完整：缺少 BREVO_API_KEY，無法寄送安裝信。");

  // 回覆要回到收信的地方（範本寫「直接回這封信」）。寄件人仍是 no-reply，所以用 replyTo
  const replyTo = env("CONTACT_FROM") || "contact@howweichi.me";
  try {
    await mail({ to: row.email, ...playEmail(row.nickname, row.email, b.collab === true, groupUrl(env)), replyTo });
  } catch {
    return fail(req, "mail", "安裝信寄送失敗，可以重新寄送。");
  }
  const marked = await db.rpc("beta_mark_invited", { p_id: row.id });
  if (marked.error || !marked.data) {
    // 信已經寄出去了，記錄失敗：講清楚，不要讓人直接再按一次（會重寄）
    return fail(req, "server", "安裝信已寄出，但紀錄更新失敗。請勿重新寄送，並改用「標記為已寄送」。");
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
  if (!r.data) return fail(req, "invalid", "僅 Android 的捲字申請可標記為已寄送。");
  return json(req, { ok: true, row: r.data as Row, mailed: false });
}

const BOOKS = "juango_book_submissions";
const REVIEW = new Set(["reviews", "book", "book_tell", "name", "report", "promo", "promo_proof", "rank_lock"]);
const SETTINGS = new Set(["settings", "setting_save", "ai_credit", "ai_credit_set"]);
// 只是讀，不寫進操作紀錄
const QUIET = new Set(["reviews", "promo_proof", "list", "announces", "events", "event_count", "accounts", "logout", "settings", "ai_credit"]);

async function reviews(req: Request, db: Db, env: Env, mail: Mail | null, b: Record<string, unknown>, who: Who): Promise<Response> {
  if (b.action === "reviews") {
    const r = await db.rpc("admin_reviews");
    if (r.error || !r.data) return fail(req, "server", M.server);
    const all = r.data as Record<string, unknown>;
    // 沒有權限的那幾段給空的；檢舉名單的 Email 要能看使用者才給
    const part = (perm: string, key: string) => can(who, perm) ? (all[key] as Record<string, unknown>[] | undefined) ?? [] : [];
    const reported = part("names", "reported").map(({ email, ...x }) => can(who, "users") ? { ...x, email } : x);
    return json(req, { ok: true, books: part("books", "books"), names: part("names", "names"), reported, promo: part("promo", "promo") });
  }
  const note = typeof b.note === "string" ? b.note.trim().slice(0, 200) : "";
  // notify：{ title, body }，處理完通知對方。權限和內容都先檢查，不行就什麼都不改
  if (b.notify != null && !can(who, "reply")) return fail(req, "forbidden", "此帳號沒有通知對方的權限。");
  if (b.action === "report") return report(req, db, env, mail, b);
  const checked = b.notify == null ? null : words(b.notify);
  if (typeof checked === "string") return fail(req, "invalid", checked);
  const w: Words | null = checked;
  if (b.action === "name") {
    if (typeof b.text !== "string" || !b.text || typeof b.bad !== "boolean") return fail(req, "invalid", M.invalid);
    // 處理完檢舉就結案了，要先記下是誰檢舉的
    const people = w ? await db.rpc("admin_name_reporters", { p_text: b.text }) : null;
    if (people?.error) return fail(req, "server", M.server);
    const r = await db.rpc("admin_name_decide", { p_text: b.text, p_bad: b.bad });
    if (r.error) return fail(req, "server", M.server);
    if (!w) return json(req, { ok: true, message: r.data });
    const ids = (people!.data ?? []) as string[];
    let told = 0;
    for (const id of ids) {
      const s = await notify(db, env, mail, { table: "juango_nickname_reports", id, kind: b.bad ? "fixed" : "wontfix" }, w);
      if (s === "push" || s === "mail") told++;
    }
    return json(req, { ok: true, message: r.data, told, people: ids.length });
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
    if (r.error) return fail(req, "server", M.server);
    // 投稿的人可能剛好收回了
    if (r.data === "找不到這份投稿") return fail(req, "not_found", "找不到這份投稿，投稿者可能已收回。");
    if (r.data !== "已公開" && r.data !== "已退回") return fail(req, "invalid", `${r.data}。`);
    const sent = w ? await notify(db, env, mail, { table: BOOKS, id: String(b.id), kind: b.approve ? "approved" : "rejected" }, w) : undefined;
    return json(req, { ok: true, message: r.data, sent });
  }
  if (b.action === "book_tell") {   // 已經處理過的（包括 AI 審的）補發通知。kind 要和現在的狀態一樣
    if (!w || !Number.isSafeInteger(b.id) || (b.kind !== "approved" && b.kind !== "rejected")) return fail(req, "invalid", M.invalid);
    const sent = await notify(db, env, mail, { table: BOOKS, id: String(b.id), kind: b.kind }, w);
    if (sent === "gone") return fail(req, "not_found", "投稿已收回或狀態已變更，請重新整理。");
    return sent === "none" ? fail(req, "invalid", "通知未送出：投稿者未開啟通知，且無法寄送 Email。") : json(req, { ok: true, sent });
  }
  if (typeof b.id !== "string" || !UUID.test(b.id)) return fail(req, "not_found", M.not_found);
  if (b.action === "promo_proof") {
    const r = await db.rpc("admin_promo_proof", { p_id: b.id });
    const url = typeof r.data === "string" ? await db.signedView?.("promo-proofs", r.data, 300) : null;
    return url ? json(req, { ok: true, url }) : fail(req, "not_found", "沒有截圖，或截圖無法開啟。");
  }
  // 核准本來就會寄啟用信，不另外通知
  if (typeof b.approve !== "boolean" || (b.approve && w)) return fail(req, "invalid", M.invalid);
  const r = await db.rpc("admin_promo_decide", { p_id: b.id, p_ok: b.approve, p_note: note });
  if (r.error) return fail(req, "server", M.server);
  if (!r.data) return fail(req, "invalid", "這筆申請已處理，請重新整理。");
  if (!b.approve) return json(req, { ok: true, status: r.data, mailed: false, sent: w ? await notify(db, env, mail, { table: "promo_claims", id: b.id, kind: "rejected" }, w) : undefined });
  const sent = mail ? await sendApproved(db, mail, [b.id], 1) : null;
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
    if (!r.error && r.data == null) return fail(req, "invalid", "［］裡的欄位不存在，請使用上方的按鈕插入；一般括號請改用【】。");
    return r.error ? fail(req, "server", M.server) : json(req, { ok: true, id: r.data });
  }
  if (!Number.isSafeInteger(b.id)) return fail(req, "not_found", "找不到這則公告。");
  let r;
  if (b.action === "announce_all") {
    const at = b.at == null ? null : typeof b.at === "string" ? Date.parse(b.at) : NaN;
    if (at !== null && !(at > Date.now() && at < Date.now() + YEAR)) return fail(req, "invalid", "預約時間必須晚於現在，且在一年之內。");
    // 選了版本卻是空的或看不懂，不能當成「全部」
    const v = b.versions ?? null;
    if (v !== null && !(Array.isArray(v) && v.length && v.length <= 50 && v.every((x) => typeof x === "string" && /^(ios|android) ([0-9.]{1,19} \([0-9]{1,8}\)|\?)$/.test(x)))) return fail(req, "invalid", "請選至少一個版本。");
    r = await db.rpc("admin_announce_release", { p_id: b.id, p_at: at === null ? null : new Date(at).toISOString(), p_versions: v });
  } else r = await db.rpc(b.action === "announce_again" ? "admin_announce_again" : "admin_announce_cancel", { p_id: b.id });
  if (r.error) return fail(req, "server", M.server);
  if (r.data === "unseen") return fail(req, "invalid", "尚未有開發帳號的手機收到這則公告，請先發送測試。");
  return r.data === "ok" ? json(req, { ok: true }) : fail(req, "invalid", "公告狀態已變更，請重新整理。");
}

export async function handle(req: Request, db: Db, env: Env, mail: Mail | null, fetcher: typeof fetch = fetch): Promise<Response> {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors(req) });
  if (req.method !== "POST") return fail(req, "invalid", M.invalid);

  const b = await body(req);
  if (b?.action === "login") return login(req, db, env, b);
  const action = String(b?.action), often = REVIEW.has(action) || ANNOUNCE.has(action) || EVENTS.has(action) || ACCOUNTS.has(action) || SETTINGS.has(action);
  const who = await whoIs(req, db, env, often ? { kind: "admin-review", limit: 300 } : { kind: "admin", limit: 300 }, b?.action);
  if (who instanceof Response) return who;
  if (!b) return fail(req, "invalid", M.invalid);
  const res = await act(req, db, env, mail, fetcher, who, b);
  // 誰做了什麼。記不進去不影響已經做完的事
  if (res.ok && !QUIET.has(action)) {
    const r = await db.rpc("adm_log", { p_username: who.name, p_action: action + (b.approve === false || b.bad === false || b.status === "pending" || b.locked === false || b.ignored === false || b.disabled === false ? ":no" : b.status === "working" ? ":working" : ""),
      p_target: String((typeof b.username === "string" ? b.username.trim().toLowerCase() : null) ?? b.text ?? b.pid ?? b.title ?? b.id ?? (action === "setting_save" ? `${b.key} ${b.value}` : action === "ai_credit_set" ? `${b.add === true ? "+" : ""}US$${Number(b.micros) / 1e6}` : "")) }).catch(() => null);
    if (!r || r.error) console.error("後台操作紀錄沒寫進去", action);
  }
  return res;
}

async function act(req: Request, db: Db, env: Env, mail: Mail | null, fetcher: typeof fetch, who: Who, b: Record<string, unknown>): Promise<Response> {
  const action = String(b.action);
  if (ACCOUNTS.has(action)) return accounts(req, db, who, b);
  if (REVIEW.has(action)) return reviews(req, db, env, mail, b, who);
  if (ANNOUNCE.has(action)) return announces(req, db, b);
  if (EVENTS.has(action)) return events(req, db, b);
  if (SETTINGS.has(action)) {
    if (!who.owner) return fail(req, "forbidden", "此帳號沒有這項權限。");
    if (action === "ai_credit" || action === "ai_credit_set") {
      if (action === "ai_credit_set") {
        if (!Number.isSafeInteger(b.micros) || typeof b.add !== "boolean") return fail(req, "invalid", M.invalid);
        const r = await db.rpc("ai_credit_set", { p_micros: b.micros, p_add: b.add });
        if (r.error) return fail(req, "server", M.server);
        if (r.data !== true) return fail(req, "invalid", "金額超出允許範圍，或尚未設定餘額。");
      }
      const r = await db.rpc("ai_credit");
      return r.error || !r.data ? fail(req, "server", M.server) : json(req, { ok: true, credit: r.data });
    }
    if (action === "setting_save") {
      if (typeof b.key !== "string" || !Number.isSafeInteger(b.value)) return fail(req, "invalid", M.invalid);
      const r = await db.rpc("adm_setting_save", { p_key: b.key, p_value: b.value });
      if (r.error) return fail(req, "server", M.server);
      if (r.data !== true) return fail(req, "invalid", "數值超出允許範圍。");
    }
    const r = await db.rpc("adm_settings");
    return r.error || !r.data ? fail(req, "server", M.server) : json(req, { ok: true, settings: r.data });
  }

  if (b.action === "list") {
    const r = await db.rpc("beta_list");
    if (r.error) return fail(req, "server", M.server);
    return json(req, { rows: (r.data as Row[] | null) ?? [], group: !!groupUrl(env) });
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
  if (row.ignored_at) return fail(req, "invalid", "這筆申請已略過，請先取消略過再贈送 Pro。");
  if (row.app && row.app !== "juango") return fail(req, "invalid", M.no_pro);
  if (row.pro_granted_at) return json(req, { ok: true, row, mailed: false, already: true });
  if (!user_id) return fail(req, "no_account", M.no_account);

  const rcKey = env("REVENUECAT_SECRET_KEY");
  if (!rcKey) return fail(req, "config", "伺服器設定不完整：缺少 REVENUECAT_SECRET_KEY，請看 supabase/functions/README.md。");
  // 自動處理也可能正在開同一筆：先佔住，到期日也由資料庫記下
  const claim = await db.rpc("beta_manual_claim", { p_id: row.id, p_expires: new Date(addMonths(Date.now(), PRO_MONTHS)).toISOString() });
  if (claim.error) return fail(req, "server", M.server);
  if (typeof claim.data !== "string") return fail(req, "invalid", "正在贈送 Pro，請於幾分鐘後重新整理。");
  const done = await grantPro(db, env, fetcher, { id: row.id, user_id, expires_at: claim.data });
  if (!done.row) {
    await db.rpc("beta_try_done", { p_id: row.id });
    return fail(req, done.at!, M[done.at!]);
  }
  const out = done.row as Row;
  const mailed = await mailGranted(db, mail, out);   // 信寄不出去只回報，Pro 已經開好
  return json(req, { ok: true, row: out, mailed });
}
