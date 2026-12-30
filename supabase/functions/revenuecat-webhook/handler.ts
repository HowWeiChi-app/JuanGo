// RevenueCat webhook → user_subscriptions（supabase/29_商店訂閱.sql）。
// 這裡只做「事件 → 要寫的資料」；去重、事件先後、寫入在 juango_store_apply 一次交易完成。
// 不依賴 Deno，node 也能測（functions/test/store.test.ts）。
//
// 回應：200 {result}＝收到了不用重送；401 密鑰不對；500 沒寫成功，RevenueCat 會重送。
// 登入的人用 Supabase user id 當 RevenueCat 的 App User ID；沒登入的是匿名 ID，先記 no_user。
import { type Env, sameSecret } from "../_shared/http.ts";
import type { Db } from "../_shared/db.ts";

export const PASS_DAYS = 180;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const PLATFORM: Record<string, string> = { APP_STORE: "app_store", MAC_APP_STORE: "app_store", PLAY_STORE: "play_store" };

type Kind = "renewing" | "prepaid" | "tip";
type Status = "active" | "grace" | "canceled" | "expired" | "refunded";
export type Change =
  // anon：沒登入時買的，只有 RevenueCat 的匿名 ID；登入合併後 App 拿它認領（30_認領匿名購買.sql）
  & { event_id: string; type: string; event_at: string; users: string[]; anon?: string[] }
  & (
    | { transfer_from: string[] }
    | {
      platform: string; product_id: string; kind: Kind; transaction_id: string;
      purchased_at: string | null; expires_at: string | null; days: number | null; status: Status;
      // 分析用：TestFlight 和 App 審核是沙盒；金額是美元，退款（負數）不寫；兌換碼送的有 offer_code
      sandbox: boolean | null; price: number | null; offer_code: string | null;
    }
  );

export function product(id: string): { product_id: string; kind: Kind } | null {
  const p = id.split(":")[0]; // Google Play 是「訂閱 ID:base plan ID」
  if (/^(juango|gos)\.pro_(monthly|yearly)$/.test(p)) return { product_id: p, kind: "renewing" };
  if (p === "juango.pass_180") return { product_id: p, kind: "prepaid" };
  if (p === "juango.tip.mars") return { product_id: p, kind: "tip" };
  return null;
}

const str = (v: unknown): string => typeof v === "string" ? v : "";
const list = (v: unknown): string[] => Array.isArray(v) ? v.map(str) : [];
const uuids = (ids: string[]): string[] => [...new Set(ids.filter((x) => UUID.test(x)).map((x) => x.toLowerCase()))];
const anonymous = (users: string[], ids: string[]): { anon?: string[] } => {
  const anon = [...new Set(ids.filter((x) => x.startsWith("$RCAnonymousID:")))];
  return !users.length && anon.length ? { anon } : {};
};
const iso = (ms: unknown): string | null => typeof ms === "number" && Number.isFinite(ms) ? new Date(ms).toISOString() : null;

// 這個事件讓這筆紀錄變成什麼狀態；null = 不用寫
function statusOf(e: Record<string, unknown>, kind: Kind): Status | null {
  const refund = e.cancel_reason === "CUSTOMER_SUPPORT" || (typeof e.price === "number" && e.price < 0);
  switch (e.type) {
    case "INITIAL_PURCHASE":
    case "NON_RENEWING_PURCHASE":
    case "RENEWAL": // Google Play 預付方案再買一次也可能是 RENEWAL
    case "REFUND_REVERSED":
      return "active";
    case "UNCANCELLATION":
    case "SUBSCRIPTION_EXTENDED":
      return kind === "renewing" ? "active" : null;
    case "CANCELLATION":
      if (refund) return "refunded";
      // 扣款失敗由 BILLING_ISSUE 處理（它帶寬限期），這裡不能把寬限期蓋掉
      return kind === "renewing" && e.cancel_reason !== "BILLING_ERROR" ? "canceled" : null;
    case "BILLING_ISSUE":
      return kind === "renewing" ? "grace" : null;
    case "EXPIRATION":
      return kind === "renewing" ? "expired" : null; // 衝刺包的到期日由天數算
    default:
      // PRODUCT_CHANGE（換方案生效時另有購買／續訂事件）、SUBSCRIPTION_PAUSED（到期才停）、
      // TEMPORARY_ENTITLEMENT_GRANT、TEST 和以後新增的事件
      return null;
  }
}

/** 事件 → 要寫的資料；字串是不處理的原因 */
export function toChange(e: Record<string, unknown>): Change | string {
  const id = str(e.id), type = str(e.type), at = iso(e.event_timestamp_ms);
  if (!id || !type || !at) return "invalid";
  const head = { event_id: id, type, event_at: at };

  if (type === "TRANSFER") {
    const from = uuids(list(e.transferred_from)), users = uuids(list(e.transferred_to));
    return from.length ? { ...head, users, ...anonymous(users, list(e.transferred_to)), transfer_from: from } : "ignored";
  }

  const p = product(str(e.product_id));
  const platform = PLATFORM[str(e.store)];
  if (!p || !platform) return "ignored"; // 別的 App 的商品、RevenueCat 後台送的 promotional 等
  const status = statusOf(e, p.kind);
  if (!status) return "ignored";
  // 訂閱型整個訂閱一列；衝刺包和贊助每次購買一列
  const txn = p.kind === "renewing" ? str(e.original_transaction_id) || str(e.transaction_id) : str(e.transaction_id);
  if (!txn) return "invalid";

  let expires: string | null = null;
  if (p.kind === "renewing") {
    expires = iso(e.expiration_at_ms);
    if (status === "grace") expires = iso(e.grace_period_expiration_at_ms) ?? expires;
    if (status === "expired" && (!expires || expires > at)) expires = at;
    if (!expires) return "invalid";
  }
  const ids = [str(e.app_user_id), str(e.original_app_user_id), ...list(e.aliases)];
  const users = uuids(ids);
  return {
    ...head,
    users,
    ...anonymous(users, ids),
    platform, ...p, transaction_id: txn,
    purchased_at: iso(e.purchased_at_ms), expires_at: expires,
    days: p.kind === "prepaid" ? PASS_DAYS : null,
    status,
    sandbox: e.environment === "SANDBOX" ? true : e.environment === "PRODUCTION" ? false : null,
    price: typeof e.price === "number" && e.price >= 0 && status !== "refunded" ? e.price : null,
    offer_code: str(e.offer_code) || null,
  };
}

const reply = (result: string, status = 200) =>
  new Response(JSON.stringify({ result }), { status, headers: { "Content-Type": "application/json" } });

export async function handle(req: Request, db: Db, env: Env): Promise<Response> {
  if (req.method !== "POST") return reply("method", 405);
  const secret = env("REVENUECAT_WEBHOOK_AUTH") ?? "";
  if (secret.length < 24) return reply("config", 500);
  if (!sameSecret(req.headers.get("authorization") ?? "", secret)) return reply("unauthorized", 401);

  let e: unknown;
  try { e = (await req.json())?.event; } catch { return reply("invalid", 400); }
  if (!e || typeof e !== "object") return reply("invalid", 400);
  const ev = e as Record<string, unknown>;

  // 沙盒購買（TestFlight、App 審核）預設照寫；設 STORE_SANDBOX=ignore 就不寫
  if (ev.environment === "SANDBOX" && env("STORE_SANDBOX") === "ignore") return reply("ignored");

  const change = toChange(ev);
  if (change === "invalid") {
    console.error("revenuecat: invalid event", str(ev.type), str(ev.id));
    return reply("invalid", 400);
  }
  if (typeof change === "string") return reply(change);

  const r = await db.rpc("juango_store_apply", { p: change });
  if (r.error) {
    console.error("juango_store_apply failed", r.error.message);
    return reply("server", 500);
  }
  if (r.data === "no_user") console.warn("revenuecat: no account for event", change.type, change.event_id);
  return reply(String(r.data));
}
