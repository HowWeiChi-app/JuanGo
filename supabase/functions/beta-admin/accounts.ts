// 後台的成員帳號（66_後台帳號.sql）。
//   { action: 'login', username, password } → { ok, token, name, must_change }：不用 x-admin-key。同一個 IP、同一個帳號每小時各 20 次
//   { action: 'password', old, new }、{ action: 'logout' } → { ok }：成員自己用
//   只有管理員：{ action: 'accounts' } → { ok, accounts, log }；
//   { action: 'account_add' | 'account_reset', username } → { ok, password }：初始密碼只回這一次，第一次登入要改掉；
//   { action: 'account_disable', username, disabled }、{ action: 'account_perms', username, perms }、
//   { action: 'account_logout', username }（登出所有裝置）、{ action: 'account_delete', username } → { ok }
import { clientIp, type Env, fail, json, sameSecret, sha256 } from "../_shared/http.ts";
import { BETA_MESSAGES as M } from "../_shared/beta-rules.ts";
import type { Db } from "../_shared/db.ts";
import { hit, OWNER, PERMS, type Who } from "../_shared/admin-auth.ts";

export const ACCOUNTS = new Set(["accounts", "account_add", "account_reset", "account_disable", "account_perms", "account_logout", "account_delete", "password", "logout"]);
const NAME = /^[a-z0-9][a-z0-9._-]{2,19}$/, WRONG = "帳號或密碼錯誤。";
const hex = (b: Uint8Array) => [...b].map((x) => x.toString(16).padStart(2, "0")).join("");
const random = (n: number) => crypto.getRandomValues(new Uint8Array(n));

export async function pbkdf2(password: string, salt: string): Promise<string> {
  const te = new TextEncoder();
  const k = await crypto.subtle.importKey("raw", te.encode(password), "PBKDF2", false, ["deriveBits"]);
  return hex(new Uint8Array(await crypto.subtle.deriveBits({ name: "PBKDF2", hash: "SHA-256", salt: te.encode(salt), iterations: 600_000 }, k, 256)));
}
/** 初始密碼：不含容易看錯的 0 O 1 l I */
function initial(): string {
  const set = "abcdefghjkmnpqrstuvwxyz23456789";   // 31 個字，捨去 248 以上才平均
  let out = "";
  while (out.length < 14) for (const x of random(32)) if (x < 248 && out.length < 14) out += set[x % 31];
  return out;
}

export async function login(req: Request, db: Db, env: Env, b: Record<string, unknown>): Promise<Response> {
  const name = typeof b.username === "string" ? b.username.trim().toLowerCase() : "", password = typeof b.password === "string" ? b.password : "";
  for (const who of [clientIp(req), "login:" + name.slice(0, 40)]) {
    const h = await hit(db, env, who, { kind: "admin-login", limit: 20 });
    if (h !== "ok") return fail(req, h, h === "rate" ? "登入次數過多，請一小時後再試。" : M.server);
  }
  if (!NAME.test(name) || name === OWNER || !password || password.length > 200) return fail(req, "unauthorized", WRONG);
  const r = await db.rpc("adm_account", { p_username: name });
  if (r.error) return fail(req, "server", M.server);
  const a = r.data as { salt: string; hash: string; must_change: boolean } | null;
  // 沒有這個帳號也算一次，從時間看不出帳號存不存在
  const hash = await pbkdf2(password, a?.salt ?? "none");
  if (!a || !sameSecret(hash, a.hash)) return fail(req, "unauthorized", WRONG);
  const token = "adms_" + hex(random(32));
  const ok = await db.rpc("adm_login", { p_username: name, p_hash: a.hash, p_token: await sha256(token) });
  if (ok.error) return fail(req, "server", M.server);
  return ok.data === true ? json(req, { ok: true, token, name, must_change: a.must_change }) : fail(req, "unauthorized", WRONG);
}

export async function accounts(req: Request, db: Db, who: Who, b: Record<string, unknown>): Promise<Response> {
  if (b.action === "logout") {
    if (who.token && (await db.rpc("adm_logout", { p_token: who.token })).error) return fail(req, "server", M.server);
    return json(req, { ok: true });
  }
  if (b.action === "password") {
    if (who.owner) return fail(req, "invalid", "管理員密碼須由伺服器設定變更。");
    if (typeof b.old !== "string" || typeof b.new !== "string" || b.old.length > 200) return fail(req, "invalid", M.invalid);
    if (b.new.length < 10 || b.new.length > 100) return fail(req, "invalid", "新密碼長度須為 10 至 100 個字元。");
    if (b.new === b.old) return fail(req, "invalid", "新密碼不可與目前密碼相同。");
    const r = await db.rpc("adm_account", { p_username: who.name });
    if (r.error) return fail(req, "server", M.server);
    const a = r.data as { salt: string; hash: string } | null;
    if (!a || !sameSecret(await pbkdf2(b.old, a.salt), a.hash)) return fail(req, "invalid", "目前密碼錯誤。");
    const salt = hex(random(16));
    const ok = await db.rpc("adm_password", { p_username: who.name, p_old: a.hash, p_salt: salt, p_hash: await pbkdf2(b.new, salt), p_token: who.token });
    return ok.error || ok.data !== true ? fail(req, "server", M.server) : json(req, { ok: true });
  }
  if (!who.owner) return fail(req, "forbidden", "此帳號沒有這項權限。");
  if (b.action === "accounts") {
    const r = await db.rpc("adm_accounts");
    return r.error || !r.data ? fail(req, "server", M.server) : json(req, { ok: true, ...(r.data as object) });
  }
  const name = typeof b.username === "string" ? b.username.trim().toLowerCase() : "";
  if (!NAME.test(name) || name === OWNER) return fail(req, "invalid", "帳號須為 3 至 20 個英文小寫字母或數字，可含 . _ -，且不可使用 admin。");
  if (b.action === "account_disable") {
    if (typeof b.disabled !== "boolean") return fail(req, "invalid", M.invalid);
    const r = await db.rpc("adm_account_disable", { p_username: name, p_disabled: b.disabled });
    if (r.error) return fail(req, "server", M.server);
    return r.data === true ? json(req, { ok: true }) : fail(req, "not_found", "找不到這個帳號。");
  }
  if (b.action === "account_perms") {
    const perms = b.perms;
    if (!Array.isArray(perms) || !perms.every((p) => typeof p === "string" && Object.hasOwn(PERMS, p))) return fail(req, "invalid", M.invalid);
    const r = await db.rpc("adm_account_perms", { p_username: name, p_perms: [...new Set(perms)] });
    if (r.error) return fail(req, "server", M.server);
    return r.data === true ? json(req, { ok: true }) : fail(req, "not_found", "找不到這個帳號。");
  }
  if (b.action === "account_logout" || b.action === "account_delete") {
    const r = await db.rpc(b.action === "account_logout" ? "adm_account_logout" : "adm_account_delete", { p_username: name });
    if (r.error) return fail(req, "server", M.server);
    return r.data === true ? json(req, { ok: true }) : fail(req, "not_found", "找不到這個帳號。");
  }
  const password = initial(), salt = hex(random(16));
  const r = await db.rpc("adm_account_set", { p_username: name, p_salt: salt, p_hash: await pbkdf2(password, salt), p_new: b.action === "account_add" });
  if (r.error) return fail(req, "server", M.server);
  if (r.data === "exists") return fail(req, "duplicate", "這個帳號已存在。");
  return r.data === "ok" ? json(req, { ok: true, password }) : fail(req, "not_found", "找不到這個帳號。");
}
