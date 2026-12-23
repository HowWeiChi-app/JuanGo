// POST admin-data：後台（捲字 Adm）讀、改、刪任何一張表的資料（SQL 63）。
// 能改能刪所有使用者的資料，所以除了後台密碼（x-admin-key）還要綁定的裝置簽名：
//   ADMIN_DEVICE_KEYS = 「裝置公鑰:Face ID 公鑰」，多台用逗號隔開（X9.63 的 base64，捲字 Adm 的「資料」分頁最下面可以複製）。
//   沒有登記的 API：光有密碼加不了裝置，要有 Supabase 專案權限的人改這個設定。
//   Header x-admin-ts（秒）和 x-admin-sig（ECDSA P-256 對 "admin-data\n<ts>\n<body>" 的簽名，r||s 的 base64）。
//   讀用裝置金鑰簽；update、delete 用 Face ID 金鑰簽（安全晶片每次都要刷臉）。
//
//   { action: 'tables' }                               → 每張表的筆數和能不能改
//   { action: 'rows', table, limit, offset, search }   → 一頁資料
//   { action: 'row', table, key }                      → 一列的完整內容和刪掉會連帶動到什麼
//   { action: 'update', table, key, rev, patch }       → 改幾個欄位
//   { action: 'delete', table, key, rev }              → 刪一列（storage.objects 走 Storage API）
//
// rev 是看到這一列時的雜湊，之後被動過就回 changed，不會蓋掉。
// 錯誤：{ error, message }。同一個 IP 每小時最多 600 次（kind 'admin-data'）。
import { clientIp, cors, type Env, fail, json, sameSecret, sha256 } from "../_shared/http.ts";
import { BETA_MESSAGES as M } from "../_shared/beta-rules.ts";
import type { Db } from "../_shared/db.ts";

export const RATE_LIMIT = 600;

const RESULTS: Record<string, string> = {
  gone: "這筆資料已經不在了，重新整理看看。",
  changed: "這筆資料剛剛被改過，重新整理後再改一次。",
  readonly: "這張表不能這樣改。",
  column: "裡面有不能改的欄位。",
};
const text = (v: unknown, max: number) => typeof v === "string" ? v.slice(0, max) : "";
const int = (v: unknown, def: number) => typeof v === "number" && Number.isFinite(v) ? Math.max(0, Math.floor(v)) : def;

const b64 = (s: string) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0));

async function signed(req: Request, raw: string, keys: string, write: boolean): Promise<boolean> {
  const ts = req.headers.get("x-admin-ts") ?? "";
  if (!/^\d{10}$/.test(ts) || Math.abs(Date.now() / 1000 - Number(ts)) > 120) return false;
  const msg = new TextEncoder().encode(`admin-data\n${ts}\n${raw}`);
  for (const pair of keys.split(",")) {
    try {
      const key = await crypto.subtle.importKey("raw", b64(pair.trim().split(":")[write ? 1 : 0]), { name: "ECDSA", namedCurve: "P-256" }, false, ["verify"]);
      if (await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, key, b64(req.headers.get("x-admin-sig") ?? ""), msg)) return true;
    } catch { /* 格式不對就是不符 */ }
  }
  return false;
}

export async function handle(req: Request, db: Db, env: Env): Promise<Response> {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors(req) });
  if (req.method !== "POST") return fail(req, "invalid", M.invalid);

  const secret = env("BETA_ADMIN_KEY");
  if (!secret || secret.length < 16) return fail(req, "config", "後端還沒設定好：BETA_ADMIN_KEY 沒設或太短（至少 16 個字元）。");

  const hit = await db.rpc("beta_rate_hit", { p_ip_hash: await sha256((env("PROMO_IP_SALT") ?? "") + clientIp(req)), p_kind: "admin-data", p_limit: RATE_LIMIT });
  if (hit.error) return fail(req, "server", M.server);
  if (hit.data !== true) return fail(req, "rate", M.rate);

  if (!sameSecret(req.headers.get("x-admin-key") ?? "", secret)) return fail(req, "unauthorized", M.unauthorized);
  // 共用的 body() 只收 1 萬字，長欄位（最多 2 萬字可改）會存不進去；這裡已經驗過密碼，放寬
  const raw = await req.text();
  let b: Record<string, unknown> | null = null;
  try {
    const v = raw.length <= 200_000 ? JSON.parse(raw) : null;
    b = v && typeof v === "object" && !Array.isArray(v) ? v : null;
  } catch { /* 不是 JSON */ }
  const keys = env("ADMIN_DEVICE_KEYS");
  if (!keys) return fail(req, "config", "後端還沒綁定任何裝置（ADMIN_DEVICE_KEYS）。");
  if (!await signed(req, raw, keys, b?.action === "update" || b?.action === "delete")) {
    return fail(req, "device", "這台裝置還沒綁定，或裝置時間不準。綁定碼在「資料」分頁最下面。");
  }
  if (!b) return fail(req, "invalid", M.invalid);

  // 資料庫擋下來（外鍵、格式不對）要讓後台看到原因
  const ask = async (fn: string, args?: Record<string, unknown>) => {
    const r = await db.rpc(fn, args);
    if (r.error) throw new Error(r.error.message);
    return r.data;
  };
  const table = text(b.table, 80), key = text(b.key, 32), rev = text(b.rev, 32);
  try {
    if (b.action === "tables") return json(req, { ok: true, data: await ask("admin_data_tables") });
    if (!table) return fail(req, "invalid", M.invalid);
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
    return out === "ok" ? json(req, { ok: true }) : fail(req, "invalid", RESULTS[String(out)] ?? M.server);
  } catch (e) {
    return fail(req, "invalid", `資料庫擋下來了：${e instanceof Error ? e.message.slice(0, 300) : e}`);
  }
}
