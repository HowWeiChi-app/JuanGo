// 活動申請的檢查規則。跟官網 site/js/promo-api.js 一樣，前端的檢查可以被繞過，所以這裡再檢查一次。
// 這個檔不依賴 Deno 或 Supabase，可以用 node 直接測（supabase/functions/test/）。

export const LIKES_MIN = 100;
export const VIEWS_MIN = 10_000;
export const PROOF_TYPES = ["image/jpeg", "image/png", "image/heic", "image/heif"];
export const PROOF_MAX = 5 * 1024 * 1024;

const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;
export function checkEmail(v: unknown): string {
  const s = typeof v === "string" ? v.trim() : "";
  if (!s) return "請填寫 Email。";
  if (!EMAIL.test(s) || s.length > 254) return "Email 格式不正確，請重新確認。";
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
// 擋掉限動、個人頁、首頁和官網自己的連結；平台從網域猜，猜不到算「其他」。
export function parsePost(raw: unknown): Post {
  let s = typeof raw === "string" ? raw.trim() : "";
  if (!s) return { error: "請貼上貼文連結。" };
  // 連同分享文字一起貼上的（小紅書、TikTok 常見），只取裡面的網址
  const found = s.match(/https?:\/\/[^\s<>"'，。、！？（）「」【】]+/i);
  s = found ? found[0] : "https://" + s;
  if (s.length > 2000) return { error: "連結過長，請貼上較短的貼文連結。" };
  let u: URL;
  const BAD = "網址格式不正確，請使用貼文的「分享 › 複製連結」取得連結後貼上。";
  const STORY = "這是限時動態的連結，限時動態不列入。請發布一般貼文後再申請。";
  try { u = new URL(s); } catch { return { error: BAD }; }
  const host = u.hostname.toLowerCase().replace(/^(www|m)\./, "");
  const path = u.pathname.replace(/\/+$/, "");
  if (host === "instagram.com" || host === "instagr.am") {
    if (/^\/(stories|s)\//i.test(path)) return { error: STORY };
    // App 分享的短網址，代碼跟貼文代碼不同，要照原樣留著
    const share = path.match(/^\/share\/(?:(p|reel)\/)?([\w-]{5,})$/i);
    if (share) return { url: `https://www.instagram.com/share/${share[1] ? share[1].toLowerCase() + "/" : ""}${share[2]}`, platform: "instagram" };
    const m = path.match(/^\/(?:[\w.]+\/)?(p|reels?|tv)\/([\w-]{5,})(?:\/.*)?$/i);
    if (!m) return { error: "這不是一般貼文的連結。請使用貼文的「分享 › 複製連結」，網址應包含 /p/ 或 /reel/。" };
    return { url: `https://www.instagram.com/${/^reel/i.test(m[1]) ? "reel" : m[1].toLowerCase()}/${m[2]}/`, platform: "instagram" };
  }
  if (host === "threads.net" || host === "threads.com") {
    const short = path.match(/^\/t\/([\w-]{5,})$/i);
    if (short) return { url: `https://www.threads.com/t/${short[1]}`, platform: "threads" };
    const m = path.match(/^\/@([\w.]+)\/post\/([\w-]{5,})(?:\/.*)?$/i);
    if (!m) return { error: "這不是 Threads 貼文的連結。請使用貼文的「分享 › 複製連結」，網址應包含 /post/。" };
    return { url: `https://www.threads.com/@${m[1]}/post/${m[2]}`, platform: "threads" };
  }
  // 其他平台：任何公開貼文的網址都收，平台從網域猜，猜不到算「其他」
  if (!/^https?:$/.test(u.protocol) || !host.includes(".") || u.username || u.password) return { error: BAD };
  if (host === "howweichi-app.github.io" || host === "howweichi.me" || host.endsWith(".howweichi.me")) return { error: "這是官網的連結，請貼上您所發布貼文的連結。" };
  if (!path || path === "/") return { error: "這是網站首頁的連結，請貼上該篇貼文的連結。" };
  const platform = guessPlatform(host);
  // 只有 /stories/ 是限動；Facebook 的 story.php 是一般貼文
  if (platform === "facebook" && /^\/stories\//i.test(path)) return { error: STORY };
  // 去掉追蹤參數。小紅書的 xsec_token 沒有就打不開，要留著；s、t 只在 X、YouTube、TikTok 是追蹤或時間
  const qs = new URLSearchParams(u.search), st = ["x", "youtube", "tiktok"].includes(platform);
  for (const k of [...qs.keys()]) if (/^(utm_|fbclid$|igsh|si$|feature$|share_|ref$|mibextid$|app_)/i.test(k) || (st && /^[st]$/i.test(k))) qs.delete(k);
  const search = qs.toString();
  const url = `https://${u.hostname.toLowerCase()}${path}${search ? "?" + search : ""}`;
  if (url.length > 300) return { error: "連結過長，請貼上較短的貼文連結。" };
  return { url, platform };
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
  if (!isCount(b.likes)) return { field: "likes", message: "讚數須為整數。" };
  if (!isCount(b.views)) return { field: "views", message: "瀏覽數須為整數。" };
  if (!reached(b.likes, b.views)) return { field: "views", message: `尚未達到門檻（${LIKES_MIN} 個讚或 ${VIEWS_MIN.toLocaleString("en-US")} 次瀏覽）。` };
  if (b.app !== "juango" && b.app !== "lingo") return { field: "app", message: "請選擇捲字或零記。" };
  if (b.device !== "ios" && b.device !== "android") return { field: "device", message: "請選擇 iPhone 或 Android。" };
  if (b.agreed !== true) return { field: "agree", message: "請勾選以確認貼文符合規定。" };
  let proof: string | null = null;
  if (b.proof_path !== undefined && b.proof_path !== null && b.proof_path !== "") {
    if (typeof b.proof_path !== "string" || !PROOF_PATH.test(b.proof_path)) return { field: "proof", message: "截圖上傳發生問題，請重新選擇。" };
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
  if (typeof type !== "string" || !PROOF_TYPES.includes(type)) return { message: "僅接受 JPG、PNG 或 HEIC 圖片。" };
  if (!Number.isInteger(size) || (size as number) <= 0 || (size as number) > PROOF_MAX) return { message: "圖片大小須在 5MB 以內。" };
  return type === "image/jpeg" ? "jpg" : type === "image/png" ? "png" : "heic";
}

export const TOKEN = /^[\w-]{20,128}$/;
