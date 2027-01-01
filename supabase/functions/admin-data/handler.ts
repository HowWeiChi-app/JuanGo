// POST admin-data：後台（捲字 Adm）讀、改、刪任何一張表的資料（SQL 63）。
// 能改能刪所有使用者的資料，所以除了後台密碼（x-admin-key）還要綁定的裝置簽名：
//   ADMIN_DEVICE_KEYS = 「裝置公鑰:Face ID 公鑰」，多台用逗號隔開（X9.63 的 base64，捲字 Adm 的「設定」頁可以複製）。
//   沒有登記的 API：光有密碼加不了裝置，要有 Supabase 專案權限的人改這個設定。
//   Header x-admin-ts（秒）和 x-admin-sig（ECDSA P-256 對 "admin-data\n<ts>\n<body>" 的簽名，r||s 的 base64）。
//   讀用裝置金鑰簽；update、delete 用 Face ID 金鑰簽（安全晶片每次都要刷臉）。
//
//   { action: 'tables' }                               → 每張表的筆數和能不能改
//   { action: 'rows', table, limit, offset, search }   → 一頁資料
//   { action: 'row', table, key }                      → 一列的完整內容和刪掉會連帶動到什麼
//   { action: 'update', table, key, rev, patch }       → 改幾個欄位
//   { action: 'delete', table, key, rev }              → 刪一列（storage.objects 走 Storage API）
//   { action: 'insert', table, values }                → 新增一列
//   { action: 'restore', id }                          → 還原 juango_admin_undo 的一筆
//   { action: 'pro', user, until }                     → 送或延長 Pro 到 until；null 是收回（64_後台帳號操作.sql）
//   { action: 'ban', user, banned }                    → 停用或恢復帳號
//   { action: 'notify', user, title, body }            → 只推播給這個人，回 phones
//   { action: 'push', token, sandbox }                 → 這台手機收後台通知；token 是 null 就取消（65_後台推播.sql）
// 讀和 push 用裝置金鑰簽，其他都要用 Face ID 金鑰簽。
//
// 成員有 data 權限時只能用 tables、rows、row，手機一樣要先登記。
// rev 是看到這一列時的雜湊，之後被動過就回 changed，不會蓋掉。
// 錯誤：{ error, message }。同一個 IP 每小時最多 600 次（kind 'admin-data'）。
import { cors, type Env, fail, json } from "../_shared/http.ts";
import { whoIs } from "../_shared/admin-auth.ts";
import { BETA_MESSAGES as M } from "../_shared/beta-rules.ts";
import type { Db } from "../_shared/db.ts";

export const RATE_LIMIT = 600;

const RESULTS: Record<string, string> = {
  gone: "這筆資料已不存在，請重新整理。",
  changed: "這筆資料已有其他變更，請重新整理後再試。",
  readonly: "這張資料表不支援這項變更。",
  column: "包含無法變更的欄位。",
  toomany: "連帶刪除的資料超過 5000 筆，無法備份，因此未刪除。",
  exists: "已有相同資料，無須還原。",
  restored: "這筆資料已還原。",
  norestore: "帳號、檔案和公告刪除後無法還原。",
  none: "使用者目前沒有贈送的 Pro。",
  dev: "開發帳號無法停用。",
};
/** 沒列在這裡的都當成寫入，要 Face ID */
const READS = new Set<unknown>(["tables", "rows", "row", "push"]);
/** 有 data 權限的成員能做的；其他（改、刪、新增、推播登記…）只有管理員 */
const VIEWS = new Set<unknown>(["tables", "rows", "row"]);
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const text = (v: unknown, max: number) => typeof v === "string" ? v.slice(0, max) : "";
const int = (v: unknown, def: number) => typeof v === "number" && Number.isFinite(v) ? Math.max(0, Math.floor(v)) : def;

const b64 = (s: string) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0));

/** 簽名對的話回這台的裝置公鑰 */
async function signed(req: Request, raw: string, keys: string, write: boolean): Promise<string | null> {
  const ts = req.headers.get("x-admin-ts") ?? "";
  if (!/^\d{10}$/.test(ts) || Math.abs(Date.now() / 1000 - Number(ts)) > 120) return null;
  const msg = new TextEncoder().encode(`admin-data\n${ts}\n${raw}`);
  for (const pair of keys.split(",")) {
    const pubs = pair.trim().split(":");
    try {
      const key = await crypto.subtle.importKey("raw", b64(pubs[write ? 1 : 0]), { name: "ECDSA", namedCurve: "P-256" }, false, ["verify"]);
      if (await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, key, b64(req.headers.get("x-admin-sig") ?? ""), msg)) return pubs[0];
    } catch { /* 格式不對就是不符 */ }
  }
  return null;
}

const LOGGED = new Set(["insert", "update", "delete", "restore", "pro", "ban", "notify"]);

export async function handle(req: Request, db: Db, env: Env): Promise<Response> {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors(req) });
  if (req.method !== "POST") return fail(req, "invalid", M.invalid);

  const who = await whoIs(req, db, env, { kind: "admin-data", limit: RATE_LIMIT }, "data");   // 管理員，或有 data 權限的成員（只能看）
  if (who instanceof Response) return who;
  // 共用的 body() 只收 1 萬字，長欄位（最多 2 萬字可改）會存不進去；這裡已經驗過密碼，放寬
  const raw = await req.text();
  let b: Record<string, unknown> | null = null;
  try {
    const v = raw.length <= 200_000 ? JSON.parse(raw) : null;
    b = v && typeof v === "object" && !Array.isArray(v) ? v : null;
  } catch { /* 不是 JSON */ }
  if (!who.owner && !VIEWS.has(b?.action)) return fail(req, "forbidden", "此帳號只能查看資料。");
  const keys = env("ADMIN_DEVICE_KEYS");
  if (!keys) return fail(req, "config", "伺服器尚未登記任何裝置（ADMIN_DEVICE_KEYS）。");
  const device = await signed(req, raw, keys, !READS.has(b?.action));
  if (!device) {
    return fail(req, "device", "這台裝置尚未登記，或裝置時間不正確。綁定碼位於「設定」頁。");
  }
  if (!b) return fail(req, "invalid", M.invalid);

  // 資料庫擋下來（外鍵、格式不對）要讓後台看到原因
  const ask = async (fn: string, args?: Record<string, unknown>) => {
    const r = await db.rpc(fn, args);
    if (r.error) throw new Error(r.error.message);
    return r.data;
  };
  const table = text(b.table, 80), key = text(b.key, 32), rev = text(b.rev, 32);
  const res = await act();
  // 做了什麼留紀錄（66），和 beta-admin 的在同一份。只寫表名和欄位名，不寫內容；記不進去不影響已經做完的事
  if (res.ok && LOGGED.has(String(b.action))) {
    const off = (b.action === "pro" && b.until === null) || (b.action === "ban" && b.banned === false);
    const what = typeof b.user === "string" ? b.user : b.action === "restore" ? String(b.id) : [table, ...Object.keys((b.patch ?? {}) as object)].join(" ");
    const r = await db.rpc("adm_log", { p_username: who.name, p_action: "data_" + b.action + (off ? ":no" : ""), p_target: what }).catch(() => null);
    if (!r || r.error) console.error("後台操作紀錄沒寫進去", b.action);
  }
  return res;

  async function act(): Promise<Response> {
  if (!b) return fail(req, "invalid", M.invalid);
  try {
    if (b.action === "push") {
      if (b.token !== null && !(typeof b.token === "string" && /^[0-9a-f]{64,200}$/.test(b.token))) return fail(req, "invalid", M.invalid);
      await ask("admin_phone_save", { p_device: device, p_token: b.token, p_sandbox: b.sandbox === true });
      return json(req, { ok: true });
    }
    if (b.action === "tables") return json(req, { ok: true, data: await ask("admin_data_tables") });
    const said = (out: unknown) => out === "ok" ? json(req, { ok: true }) : fail(req, "invalid", RESULTS[String(out)] ?? M.server);
    if (b.action === "restore") {
      return Number.isSafeInteger(b.id) ? said(await ask("admin_data_restore", { p_id: b.id })) : fail(req, "invalid", M.invalid);
    }
    if (b.action === "pro" || b.action === "ban" || b.action === "notify") {
      if (typeof b.user !== "string" || !UUID.test(b.user)) return fail(req, "invalid", M.invalid);
      if (b.action === "pro") {
        const at = b.until === null ? null : typeof b.until === "string" ? Date.parse(b.until) : NaN;
        if (Number.isNaN(at)) return fail(req, "invalid", M.invalid);
        const out = await ask("admin_pro_set", { p_user: b.user, p_until: at === null ? null : new Date(at).toISOString() });
        return out === "paid" ? json(req, { ok: true, paid: true }) : said(out);
      }
      if (b.action === "ban") {
        return typeof b.banned === "boolean" ? said(await ask("admin_account_ban", { p_user: b.user, p_ban: b.banned })) : fail(req, "invalid", M.invalid);
      }
      const title = text(b.title, 1000).trim(), words = text(b.body, 5000).trim();
      if (!title || [...title].length > 60) return fail(req, "invalid", "標題要 1 到 60 個字。");
      if (!words || [...words].length > 500) return fail(req, "invalid", "內容要 1 到 500 個字。");
      if (/[［］]/.test(title + words)) return fail(req, "invalid", "單獨通知不能用 ［］，一般括號請改用【】。");
      const phones = await ask("admin_notify", { p_user: b.user, p_title: title, p_body: words });
      return phones ? json(req, { ok: true, phones }) : fail(req, "invalid", "使用者沒有開啟通知的手機，通知未送出。");
    }
    if (!table) return fail(req, "invalid", M.invalid);
    if (b.action === "insert") {
      if (!b.values || typeof b.values !== "object" || Array.isArray(b.values)) return fail(req, "invalid", M.invalid);
      return said(await ask("admin_data_insert", { p_table: table, p_values: b.values }));
    }
    if (b.action === "rows") {
      return json(req, { ok: true, data: await ask("admin_data_rows", { p_table: table, p_limit: int(b.limit, 25), p_offset: int(b.offset, 0), p_search: text(b.search, 100) }) });
    }
    if (!key) return fail(req, "invalid", M.invalid);
    if (b.action === "row") {
      const data = await ask("admin_data_row", { p_table: table, p_key: key });
      return data ? json(req, { ok: true, data }) : fail(req, "not_found", RESULTS.gone);
    }
    if (b.action !== "update" && b.action !== "delete") return fail(req, "invalid", M.invalid);
    if (!rev) return fail(req, "invalid", M.invalid);
    const del = b.action === "delete";
    const patch = b.patch && typeof b.patch === "object" && !Array.isArray(b.patch) ? b.patch : null;
    if (!del && !patch) return fail(req, "invalid", M.invalid);

    if (del && table === "storage.objects") {
      const row = await ask("admin_data_row", { p_table: table, p_key: key }) as { rev: string; v: { bucket_id: string; name: string } } | null;
      if (!row) return fail(req, "not_found", RESULTS.gone);
      if (row.rev !== rev) return fail(req, "invalid", RESULTS.changed);
      if (!db.removeFrom) return fail(req, "server", M.server);
      await db.removeFrom(row.v.bucket_id, [row.v.name]);
      return json(req, { ok: true });
    }
    const out = await ask("admin_data_apply", { p_table: table, p_key: key, p_rev: rev, p_patch: del ? null : patch, p_delete: del });
    return said(out);
  } catch (e) {
    return fail(req, "invalid", `資料庫擋下來了：${e instanceof Error ? e.message.slice(0, 300) : e}`);
  }
  }
}
