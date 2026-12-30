// 捲字和零記測試版（官網 /download/juango/、/download/lingo/ 和本機後台）的檢查規則和訊息。
// 跟官網 js/beta-api.js 一樣；前端的檢查可以被繞過，所以 beta-signup 再檢查一次。改選項要兩邊一起改。
// 這個檔不依賴 Deno 或 Supabase，可以用 node 直接測（supabase/functions/test/）。
import { checkEmail } from "./rules.ts";

// 「你在哪裡知道捲字的？」
export const SOURCES = ["instagram", "threads", "facebook", "tiktok", "youtube", "x", "dcard", "xiaohongshu", "friend", "school", "search", "other"] as const;
export const OS = ["ios", "android"] as const;
export const NAME_MAX = 20;

export function checkName(v: unknown): string {
  const s = typeof v === "string" ? v.trim() : "";
  if (!s) return "請填一個暱稱。";
  if ([...s].length > NAME_MAX) return `暱稱最多 ${NAME_MAX} 個字。`;
  if (/[<>]/.test(s)) return "暱稱不能有 < 或 >。";
  // 控制字元（換行、零寬字元以外的 C0/C1）會讓後台表格亂掉
  if (/[\u0000-\u001f\u007f-\u009f]/.test(s)) return "暱稱不能有換行或特殊符號。";
  return "";
}

export type Signup = { source: string; email: string; nickname: string; os: "ios" | "android" };

// 檢查整份申請。成功回傳正規化的資料，失敗回傳 { field, message }。field 是官網表單題目的 id。
export function checkSignup(b: Record<string, unknown>): Signup | { field: string; message: string } {
  if (typeof b.source !== "string" || !(SOURCES as readonly string[]).includes(b.source)) return { field: "source", message: "請選一個。" };
  const e = checkEmail(b.email);
  if (e) return { field: "email", message: e };
  const n = checkName(b.nickname);
  if (n) return { field: "nickname", message: n };
  if (b.os !== "ios" && b.os !== "android") return { field: "os", message: "請選 iPhone 或 Android。" };
  return { source: b.source, email: (b.email as string).trim().toLowerCase(), nickname: (b.nickname as string).trim(), os: b.os };
}

// 錯誤訊息，跟官網 beta-api.js 的 MESSAGES 一樣（官網會優先顯示這裡回傳的 message）
export const BETA_MESSAGES: Record<string, string> = {
  rate: "送出太多次了，請一個小時後再試。",
  invalid: "有欄位不符合規則，請回去檢查。",
  bot: "沒有通過機器人檢查，請重新整理再試一次。",
  unauthorized: "後台密碼錯誤。",
  not_found: "找不到這筆申請。",
  no_account: "這個 Email 還沒登入過捲字。請對方先用這個 Email 在 App 裡登入一次，再按啟用。",
  revenuecat: "RevenueCat 未完成開通，Pro 尚未生效，請稍後再試。",
  config: "後端還沒設定好（缺少 Secrets），請看 supabase/README.md。",
  no_pro: "這是零記的申請。零記目前沒有 Pro，不能開通。",
  server: "伺服器出了一點問題，請稍後再試。",
};

// 有下載頁的 App。page：beta-download 出錯時轉回這裡，帶 ?link=used|expired|invalid|error；ipa、apk：安裝檔路徑的 secret 名稱
export const APPS = {
  juango: { name: "捲字", page: "https://howweichi.me/download/juango/", ipa: "BETA_IPA_PATH", apk: "BETA_APK_PATH" },
  lingo: { name: "零記", page: "https://howweichi.me/download/lingo/", ipa: "BETA_LINGO_IPA_PATH", apk: "BETA_LINGO_APK_PATH" },
} as const;
export type AppId = keyof typeof APPS;
export const appOf = (v: unknown): AppId | null => (v === "juango" || v === "lingo" ? v : null);
export const TOKEN_MINUTES = 30;
export const SIGNED_SECONDS = 60;
