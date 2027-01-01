// Edge Function 共用：CORS、JSON 回應、取 IP、雜湊、Cloudflare Turnstile 驗證。不依賴 Deno，node 也能跑。

// 只讓官網（和本機預覽）呼叫
const ORIGINS = ["https://howweichi.me", "https://howweichi-app.github.io", "http://localhost:4173", "http://127.0.0.1:4173"];

export function cors(req: Request): Record<string, string> {
  const o = req.headers.get("origin") ?? "";
  return {
    "Access-Control-Allow-Origin": ORIGINS.includes(o) ? o : ORIGINS[0],
    // x-admin-key：官網測試版後台（beta-admin）用。少了它瀏覽器的預檢會擋下來
    "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info, x-admin-key",
    "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
    "Access-Control-Max-Age": "86400",
    Vary: "Origin",
  };
}

export function json(req: Request, body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status, headers: { ...cors(req), "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store" },
  });
}

export const MESSAGES: Record<string, string> = {
  duplicate: "此 Email 或貼文已提出申請。同一個 Email、同一篇貼文僅能申請一次。",
  closed: "本活動已停止受理申請（名額已滿或活動期間已結束），感謝您的支持。",
  rate: "嘗試次數過多，請於一小時後再試。",
  invalid: "部分欄位不符合規定，請返回檢查。",
  bot: "未通過真人驗證，請重新整理頁面後再試。",
  expired: "此啟用連結已過期（寄出後 30 天內有效）。",
  redeemed: "這個連結的代碼已經兌換過了。",
  sold_out: "這個平台的兌換碼發完了。",
  not_found: "查無此啟用連結，請確認網址與信件中的連結相同。",
  server: "伺服器發生錯誤，請稍後再試。",
  no_account: "查無以此 Email 登入的捲字帳號。請先於 App 內以此 Email 登入，再返回本頁啟用。",
  used_account: "此捲字帳號已領取過本活動的 Pro。",
};
const STATUS: Record<string, number> = {
  duplicate: 409, closed: 410, rate: 429, invalid: 400, bot: 403, expired: 410, redeemed: 410, sold_out: 409, not_found: 404, server: 500,
  // 測試版（beta-*）另外用到的
  unauthorized: 401, device: 403, forbidden: 403, must_change: 403, no_account: 409, used_account: 409, revenuecat: 502, config: 500,
};

// 比對密碼，花的時間跟哪裡不一樣無關
export function sameSecret(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return d === 0;
}

export function fail(req: Request, code: string, message?: string, field?: string): Response {
  return json(req, { error: code, message: message ?? MESSAGES[code], ...(field ? { field } : {}) }, STATUS[code] ?? 400);
}

export async function body(req: Request): Promise<Record<string, unknown> | null> {
  if (!(req.headers.get("content-type") ?? "").includes("application/json")) return null;
  const text = await req.text();
  if (text.length > 10_000) return null;
  try {
    const v = JSON.parse(text);
    return v && typeof v === "object" && !Array.isArray(v) ? v : null;
  } catch { return null; }
}

export function clientIp(req: Request): string {
  return req.headers.get("cf-connecting-ip") ?? req.headers.get("x-forwarded-for")?.split(",")[0].trim() ?? req.headers.get("x-real-ip") ?? "unknown";
}

export async function sha256(s: string): Promise<string> {
  const buf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

// 一次性 token：32 bytes，base64url
export function newToken(): string {
  const b = crypto.getRandomValues(new Uint8Array(32));
  return btoa(String.fromCharCode(...b)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

// why：沒通過時拿到原因（Cloudflare 的 error-codes，不含任何密鑰），用來分辨是密鑰設錯還是 token 的問題
export async function turnstileOk(
  token: unknown, ip: string, secret: string | undefined, fetcher = fetch, why: (codes: string) => void = () => {},
): Promise<boolean> {
  if (!secret) return false;
  if (typeof token !== "string" || !token || token.length > 2048) { why("no-token"); return false; }
  const form = new FormData();
  form.append("secret", secret);
  form.append("response", token);
  if (ip !== "unknown") form.append("remoteip", ip);
  try {
    const r = await fetcher("https://challenges.cloudflare.com/turnstile/v0/siteverify", { method: "POST", body: form });
    const d = await r.json();
    if (d.success === true) return true;
    why([d["error-codes"]].flat().filter(Boolean).join(",") || "unknown");
    return false;
  } catch { why("siteverify-unreachable"); return false; }
}

export type Env = (k: string) => string | undefined;
