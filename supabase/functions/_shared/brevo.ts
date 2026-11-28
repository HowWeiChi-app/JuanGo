// 所有 Edge Function 都用 Brevo 寄信（HTTPS API）。系統通知的寄件人是 no-reply@howweichi.me，不能直接回覆，需要回覆的信帶 replyTo；
// 聯絡我們的信改用 contact@howweichi.me（呼叫時傳 from，可用 secret CONTACT_FROM 換）。
// secrets：BREVO_API_KEY（Brevo › SMTP & API › API keys，是 xkeysib- 開頭的 API key，不是 SMTP key）、BREVO_FROM（選填）。
// 寄件網域要先在 Brevo 驗證過。不依賴 Deno，node 也能測。
import type { Env } from "./http.ts";
import type { Mail } from "./mail-type.ts";

export const BREVO_FROM = "no-reply@howweichi.me";
export const CONTACT_FROM = "contact@howweichi.me";

export function brevo(env: Env, fetcher: typeof fetch = fetch, name?: string, from?: string): Mail | null {
  // 貼到 Secrets 時常多帶空白、換行或引號
  const key = env("BREVO_API_KEY")?.trim().replace(/^["']+|["']+$/g, "");
  if (!key) return null;
  const sender = { name: name || env("PROMO_FROM_NAME") || "HowWeiChi", email: from || env("BREVO_FROM") || BREVO_FROM };
  return async (m) => {
    const res = await fetcher("https://api.brevo.com/v3/smtp/email", {
      method: "POST",
      headers: { "api-key": key, "content-type": "application/json", accept: "application/json" },
      body: JSON.stringify({
        sender, to: [{ email: m.to }], subject: m.subject, textContent: m.text, htmlContent: m.html,
        ...(m.replyTo ? { replyTo: { email: m.replyTo } } : {}),
      }),
    });
    if (!res.ok) throw new Error(`Brevo ${res.status}: ${(await res.text()).slice(0, 300)}${res.status === 401 ? keyShape(key) : ""}`);
  };
}

// 金鑰被拒絕時記下「貼進來的東西長什麼樣子」，只有種類、長度、有沒有奇怪字元，不含金鑰本身
function keyShape(key: string): string {
  const kind = key.startsWith("xkeysib-") ? "xkeysib- 開頭" : key.startsWith("xsmtpsib-") ? "是 SMTP key" : "不是 xkeysib- 開頭";
  return `（BREVO_API_KEY：${kind}，長度 ${key.length}${/[^A-Za-z0-9_-]/.test(key) ? "，含空白、星號或其他符號" : ""}）`;
}
