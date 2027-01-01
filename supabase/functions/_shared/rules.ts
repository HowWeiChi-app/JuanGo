// 活動申請的檢查規則。跟官網 site/js/promo-api.js 一樣，前端的檢查可以被繞過，所以這裡再檢查一次。
// 這個檔不依賴 Deno 或 Supabase，可以用 node 直接測（supabase/functions/test/）。

export const LIKES_MIN = 100;
export const VIEWS_MIN = 10_000;
export const PROOF_TYPES = ["image/jpeg", "image/png", "image/heic", "image/heif"];
export const PROOF_MAX = 5 * 1024 * 1024;

const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;
export function checkEmail(v: unknown): string {
  const s = typeof v === "string" ? v.trim() : "";
  if (!s) return "請填 Email。";
  if (!EMAIL.test(s) || s.length > 254) return "這個 Email 的格式不對。";
  return "";
}

// 表單「貼文發在哪裡？」的選項，跟官網 site/js/promo-api.js 的 PLATFORMS 一樣
export const PLATFORMS = ["instagram", "threads", "facebook", "tiktok", "youtube", "x", "dcard", "xiaohongshu", "other"] as const;
export type Platform = typeof PLATFORMS[number];
export type Post = { url: string; platform: Platform } | { error: string };

function guessPlatform(host: string): Platform {
  const map: [RegExp, Platform][] = [[/(^|\.)(facebook\.com|fb\.com|fb\.watch)$/, "facebook"], [/(^|\.)tiktok\.com$/, "tiktok"],
    [/(^|\.)(youtube\.com|youtu\.be)$/, "youtube"], [/(^|\.)(x\.com|twitter\.com)$/, "x"],
    [/(^|\.)dcard\.tw$/, "dcard"], [/(^|\.)(xiaohongshu\.com|xhslink\.com)$/, "xiaohongshu"]];
  return map.find(([re]) => re.test(host))?.[1] ?? "other";
}

// 跟官網 site/js/promo-api.js 的 parsePost 同一套：任何平台的公開貼文都收。
// Instagram 只收 /p/、/reel/，Threads 只收 /post/；其他平台擋掉首頁、限動和官網自己的連結，平台從網域猜，猜不到算「其他」。
export function parsePost(raw: unknown): Post {
  let s = typeof raw === "string" ? raw.trim() : "";
  if (!s) return { error: "請貼上貼文連結。" };
  if (s.length > 300) return { error: "連結太長了。" };
  if (!/^https?:\/\//i.test(s)) s = "https://" + s;
  let u: URL;
  try { u = new URL(s); } catch { return { error: "這不是網址。" }; }
  const host = u.hostname.toLowerCase().replace(/^(www|m)\./, "");
  const path = u.pathname.replace(/\/+$/, "");
  if (host === "instagram.com" || host === "instagr.am") {
    if (/^\/stories\//i.test(path) || /^\/s\//i.test(path)) return { error: "這是限時動態的連結，限動不算。" };
    const m = path.match(/^\/(?:[\w.]+\/)?(p|reel)\/([\w-]{5,})$/i);
    if (!m) return { error: "這不是一般貼文的連結。" };
    return { url: `https://www.instagram.com/${m[1].toLowerCase()}/${m[2]}/`, platform: "instagram" };
  }
  if (host === "threads.net" || host === "threads.com") {
    const m = path.match(/^\/@([\w.]+)\/post\/([\w-]{5,})$/i);
    if (!m) return { error: "這不是 Threads 貼文的連結。" };
    return { url: `https://www.threads.com/@${m[1]}/post/${m[2]}`, platform: "threads" };
  }
  if (!/^https?:$/.test(u.protocol) || !host.includes(".") || u.username || u.password) return { error: "這不是網址。" };
  if (host.endsWith("github.io") || host === "howweichi.me" || host.endsWith(".howweichi.me")) return { error: "這是官網的連結，請貼上你發的貼文連結。" };
  if (!path || path === "/") return { error: "這是網站首頁，請貼上那一篇貼文的連結。" };
  if (/\/stor(y|ies)\b/i.test(path)) return { error: "這是限時動態的連結，限動不算。" };
  const qs = new URLSearchParams(u.search);
  for (const k of [...qs.keys()]) if (/^(utm_|fbclid|igsh|si$|s$|t$|feature|share|ref|mibextid|xsec_|app_)/i.test(k)) qs.delete(k);
  const search = qs.toString();
  const url = `https://${u.hostname.toLowerCase()}${path}${search ? "?" + search : ""}`;
  if (url.length > 300) return { error: "連結太長了。" };
  return { url, platform: guessPlatform(host) };
}

const isCount = (n: unknown): n is number => Number.isInteger(n) && (n as number) >= 0 && (n as number) < 1e9;
export const reached = (likes: number, views: number) => likes >= LIKES_MIN || views >= VIEWS_MIN;

export type Application = {
  email: string; post_url: string; post_platform: Platform; likes: number; views: number;
  app: "juango" | "lingo"; device: "ios" | "android"; proof_path: string | null;
};

// 檢查整份申請。成功回傳正規化的資料，失敗回傳 { field, message }。
export function checkApplication(b: Record<string, unknown>): Application | { field: string; message: string } {
  const e = checkEmail(b.email);
  if (e) return { field: "email", message: e };
  const post = parsePost(b.post_url);
  if ("error" in post) return { field: "post", message: post.error };
  // 平台以連結為準；連結猜不出平台（「其他」）時，才用表單上選的
  const platform: Platform = post.platform === "other" && PLATFORMS.includes(b.platform as Platform) ? b.platform as Platform : post.platform;
  if (!isCount(b.likes)) return { field: "likes", message: "讚數要是整數。" };
  if (!isCount(b.views)) return { field: "views", message: "瀏覽數要是整數。" };
  if (!reached(b.likes, b.views)) return { field: "views", message: `還沒達到門檻（${LIKES_MIN} 個讚或 ${VIEWS_MIN.toLocaleString("en-US")} 次瀏覽）。` };
  if (b.app !== "juango" && b.app !== "lingo") return { field: "app", message: "請選捲字或零記。" };
  if (b.device !== "ios" && b.device !== "android") return { field: "device", message: "請選 iPhone 或 Android。" };
  if (b.agreed !== true) return { field: "agree", message: "請先勾選，確認貼文符合規則。" };
  let proof: string | null = null;
  if (b.proof_path !== undefined && b.proof_path !== null && b.proof_path !== "") {
    if (typeof b.proof_path !== "string" || !PROOF_PATH.test(b.proof_path)) return { field: "proof", message: "截圖上傳有問題，請重新選一次。" };
    proof = b.proof_path;
  }
  return {
    email: (b.email as string).trim().toLowerCase(), post_url: post.url, post_platform: platform,
    likes: b.likes, views: b.views, app: b.app, device: b.device, proof_path: proof,
  };
}

// 截圖路徑由 promo-apply 產生：年月/隨機 UUID.副檔名，申請時只接受這個格式
export const PROOF_PATH = /^\d{6}\/[0-9a-f-]{36}\.(jpg|png|heic)$/;
export function proofExt(type: unknown, size: unknown): string | { message: string } {
  if (typeof type !== "string" || !PROOF_TYPES.includes(type)) return { message: "只收 JPG、PNG 或 HEIC 圖片。" };
  if (!Number.isInteger(size) || (size as number) <= 0 || (size as number) > PROOF_MAX) return { message: "圖片要在 5MB 以內。" };
  return type === "image/jpeg" ? "jpg" : type === "image/png" ? "png" : "heic";
}

export const TOKEN = /^[\w-]{20,128}$/;
