// 官網聯絡表單（/contact/）的檢查規則。跟官網 js/contact-form.js 一樣；前端的檢查可以被繞過，所以 contact-send 再檢查一次。改選項要兩邊和 23_聯絡表單.sql 一起改。
// 這個檔不依賴 Deno 或 Supabase，可以用 node 直接測（supabase/functions/test/）。
import { checkName } from "./beta-rules.ts";
import { checkEmail } from "./rules.ts";

export const TOPICS = { bug: "回報問題", idea: "功能建議", account: "帳號或刪除資料", billing: "訂閱和付款", news: "校網公告有錯", other: "合作或其他" } as const;
export const ABOUT = { juango: "捲字", lingo: "零記", web: "這個網站", other: "其他或不確定" } as const;
export const MESSAGE_MIN = 5;
export const MESSAGE_MAX = 1000;

export type Contact = { topic: keyof typeof TOPICS; app: keyof typeof ABOUT; message: string; nickname: string; email: string };

// 換行統一成 \n，其他控制字元拿掉
const clean = (v: unknown) => typeof v === "string" ? v.replace(/\r\n?/g, "\n").replace(/[\u0000-\u0008\u000b-\u001f\u007f-\u009f]/g, "").trim() : "";
const has = (list: object, v: unknown) => typeof v === "string" && Object.hasOwn(list, v);

// 成功回傳正規化的資料，失敗回傳 { field, message }。field 是官網表單題目的 id。
export function checkContact(b: Record<string, unknown>): Contact | { field: string; message: string } {
  if (!has(TOPICS, b.topic)) return { field: "topic", message: "請選一個。" };
  if (!has(ABOUT, b.app)) return { field: "app", message: "請選一個。" };
  const message = clean(b.message), n = [...message].length;
  if (n < MESSAGE_MIN || n > MESSAGE_MAX) return { field: "message", message: `內容要在 ${MESSAGE_MIN} 到 ${MESSAGE_MAX} 個字之間。` };
  const nickname = checkName(b.nickname);
  if (nickname) return { field: "nickname", message: nickname };
  const email = checkEmail(b.email);
  if (email) return { field: "email", message: email };
  return {
    topic: b.topic as Contact["topic"], app: b.app as Contact["app"], message,
    nickname: (b.nickname as string).trim(), email: (b.email as string).trim().toLowerCase(),
  };
}
