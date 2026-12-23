// POST beta-signup：官網測試版下載頁（/download/juango/、/download/lingo/）填完 4 題後呼叫
//   { app?, source, email, nickname, os, website, turnstile }（app 是 juango 或 lingo，沒帶就是捲字） → { ok: true, token, expires_in: 1800 }
//   token 是一次性下載連結 beta-download?t=<token> 用的，30 分鐘內有效、只能用一次。資料庫只存雜湊。
//   同一個 Email 再填一次（官網「拿新的下載連結」）會更新申請、發一個新的 token。
//   第一次申請會寄信通知開發者（BETA_NOTIFY_EMAIL，沒設就寄到 GMAIL_USER）；同 Email 再填不會再寄。寄信在背景，不會拖慢回應，寄失敗也不影響申請。
// 錯誤：{ error, message, field? }，error 是 invalid、bot、rate、config、server。
// website 是隱藏欄位，有填就是機器人：假裝成功、不存資料。同一個 IP 每小時最多 10 次；Turnstile 驗證機器人。
import { body, clientIp, cors, type Env, fail, json, newToken, sha256, turnstileOk } from "../_shared/http.ts";
import { type AppId, appOf, APPS, BETA_MESSAGES as M, checkSignup, type Signup, TOKEN_MINUTES } from "../_shared/beta-rules.ts";
import type { Db } from "../_shared/db.ts";
import type { Mail } from "../_shared/mail-type.ts";
import { groupUrl } from "../_shared/play-mail.ts";
import { tell } from "../_shared/tell.ts";

export const LIMIT_PER_HOUR = 10;
const SOURCE_LABEL: Record<string, string> = {
  instagram: "Instagram", threads: "Threads", facebook: "Facebook", tiktok: "TikTok", youtube: "YouTube", x: "X（Twitter）",
  dcard: "Dcard", xiaohongshu: "小紅書", friend: "朋友或同學", school: "老師或學校", search: "Google 搜尋", other: "其他",
};

// 通知開發者有新的測試版申請
export function notifyEmail(a: Signup, at = new Date(), app: AppId = "juango") {
  const name = APPS[app].name;
  const todo = app === "juango" ? "到本機後台開 Pro。" : "可以到本機後台查看。";
  const os = a.os === "ios" ? "iPhone" : "Android";
  const when = at.toLocaleString("zh-TW", { timeZone: "Asia/Taipei", hour12: false });
  const lines: [string, string][] = [["暱稱", a.nickname], ["Email", a.email], ["手機", os], ["在哪裡知道", SOURCE_LABEL[a.source] ?? a.source], ["時間", when]];
  const esc = (s: string) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
  const text = `有人申請${name}測試版：

${lines.map(([k, v]) => `${k}：${v}`).join("\n")}

${todo}`;
  const html = `<div style="font:16px/1.6 -apple-system,'PingFang TC',sans-serif;color:#262421">
<p>有人申請${name}測試版：</p>
<table style="border-collapse:collapse">${lines.map(([k, v]) => `<tr><td style="padding:2px 12px 2px 0;color:#5f5a50">${k}</td><td>${esc(v)}</td></tr>`).join("")}</table>
<p>${todo}</p></div>`;
  return { subject: `${name}測試版新申請：${a.nickname}（${os}）`, text, html };
}

export async function handle(
  req: Request, db: Db, env: Env, fetcher: typeof fetch = fetch, mail: Mail | null = null,
  later: (p: Promise<unknown>) => void = (p) => { p.catch(() => {}); },
): Promise<Response> {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors(req) });
  if (req.method !== "POST") return fail(req, "invalid", M.invalid);
  const b = await body(req);
  if (!b) return fail(req, "invalid", M.invalid);

  const expires_in = TOKEN_MINUTES * 60;
  if (typeof b.website === "string" && b.website.trim()) return json(req, { ok: true, token: newToken(), expires_in });

  const skip = env("BETA_SKIP_TURNSTILE") === "1";
  if (!skip && !env("TURNSTILE_SECRET_KEY")) return fail(req, "config", "後端還沒設定好：缺少 TURNSTILE_SECRET_KEY，請看 supabase/functions/README.md。");

  const ip = clientIp(req);
  const ipHash = await sha256((env("PROMO_IP_SALT") ?? "") + ip);
  const hit = await db.rpc("beta_rate_hit", { p_ip_hash: ipHash, p_kind: "signup", p_limit: LIMIT_PER_HOUR });
  if (hit.error) return fail(req, "server", M.server);
  if (hit.data !== true) return fail(req, "rate", M.rate);

  if (!skip && !(await turnstileOk(b.turnstile, ip, env("TURNSTILE_SECRET_KEY"), fetcher))) return fail(req, "bot", M.bot);

  const app = b.app === undefined ? "juango" : appOf(b.app);
  if (!app) return fail(req, "invalid", M.invalid);
  const a = checkSignup(b);
  if ("field" in a) return fail(req, "invalid", a.message, a.field);

  const token = newToken();
  const r = await db.rpc("beta_signup", {
    p_email: a.email, p_source: a.source, p_nickname: a.nickname, p_os: a.os,
    p_token_hash: await sha256(token), p_ip_hash: ipHash, p_minutes: TOKEN_MINUTES,
    // 捲字不帶 p_app，舊版資料庫（沒有 p_app）也照樣能用
    ...(app === "juango" ? {} : { p_app: app }),
  });
  if (r.error || (r.data !== "ok" && r.data !== "new")) return fail(req, "server", M.server);

  const to = env("BETA_NOTIFY_EMAIL") || env("GMAIL_USER");
  if (r.data === "new") {
    later(tell({ db, env, http: fetcher, mail, to }, { title: `${APPS[app].name}：新的測試版申請`, body: a.os === "ios" ? "iPhone" : groupUrl(env) ? "Android，封測信會自動寄" : "Android，要加進 Play 測試名單", open: "apply" },
      notifyEmail(a, new Date(), app)).catch((e) => console.error("beta-signup 通知信寄不出去", e)));
  }
  return json(req, { ok: true, token, expires_in });
}
