// POST contact-send：官網聯絡表單（/contact/）送出時呼叫
//   { topic, app, message, nickname, email, website, turnstile } → { ok: true }
//   存進 contact_messages，再用 Brevo（寄件人 contact@howweichi.me）寄通知信給開發者（BETA_NOTIFY_EMAIL，沒設就寄到 GMAIL_USER）；直接按回覆就是回給填表單的人。
//   寄信在背景，寄失敗訊息還是在資料表裡。
// 錯誤：{ error, message, field? }，error 是 invalid、bot、rate、config、server。
// website 是隱藏欄位，有填就是機器人：假裝成功、不存資料。同一個 IP 每小時最多 5 次；Turnstile 驗證機器人。
import { body, clientIp, cors, type Env, fail, json, sha256, turnstileOk } from "../_shared/http.ts";
import { ABOUT, checkContact, type Contact, TOPICS } from "../_shared/contact-rules.ts";
import { BETA_MESSAGES as M } from "../_shared/beta-rules.ts";
import type { Db } from "../_shared/db.ts";
import type { Mail } from "../_shared/mail-type.ts";
import { tell } from "../_shared/tell.ts";

export const LIMIT_PER_HOUR = 5;

export function notifyEmail(c: Contact, at = new Date()) {
  const when = at.toLocaleString("zh-TW", { timeZone: "Asia/Taipei", hour12: false });
  const lines: [string, string][] = [["主題", TOPICS[c.topic]], ["關於", ABOUT[c.app]], ["暱稱", c.nickname], ["Email", c.email], ["時間", when]];
  const esc = (s: string) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
  const text = `${lines.map(([k, v]) => `${k}：${v}`).join("\n")}

${c.message}`;
  const html = `<div style="font:16px/1.6 -apple-system,'PingFang TC',sans-serif;color:#262421">
<table style="border-collapse:collapse">${lines.map(([k, v]) => `<tr><td style="padding:2px 12px 2px 0;color:#5f5a50">${k}</td><td>${esc(v)}</td></tr>`).join("")}</table>
<p style="white-space:pre-wrap">${esc(c.message)}</p></div>`;
  return { subject: `官網聯絡：${TOPICS[c.topic]}（${c.nickname}）`, text, html, replyTo: c.email };
}

export async function handle(
  req: Request, db: Db, env: Env, fetcher: typeof fetch = fetch, mail: Mail | null = null,
  later: (p: Promise<unknown>) => void = (p) => { p.catch(() => {}); },
): Promise<Response> {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors(req) });
  if (req.method !== "POST") return fail(req, "invalid", M.invalid);
  const b = await body(req);
  if (!b) return fail(req, "invalid", M.invalid);
  if (typeof b.website === "string" && b.website.trim()) return json(req, { ok: true });

  if (!env("TURNSTILE_SECRET_KEY")) return fail(req, "config", "後端還沒設定好：缺少 TURNSTILE_SECRET_KEY，請看 supabase/functions/README.md。");
  const ip = clientIp(req);
  const ipHash = await sha256((env("PROMO_IP_SALT") ?? "") + ip);
  // 次數上限沿用測試版的 beta_rate_hit（21_測試版下載.sql），用 kind 分開算
  const hit = await db.rpc("beta_rate_hit", { p_ip_hash: ipHash, p_kind: "contact", p_limit: LIMIT_PER_HOUR });
  if (hit.error) return fail(req, "server", M.server);
  if (hit.data !== true) return fail(req, "rate", M.rate);
  let why = "";
  if (!(await turnstileOk(b.turnstile, ip, env("TURNSTILE_SECRET_KEY"), fetcher, (c) => (why = c)))) {
    console.error("contact-send 機器人檢查沒過", why);
    return fail(req, "bot", `${M.bot}（${why}）`);
  }

  const c = checkContact(b);
  if ("field" in c) return fail(req, "invalid", c.message, c.field);

  const r = await db.rpc("contact_send", {
    p_topic: c.topic, p_app: c.app, p_message: c.message, p_nickname: c.nickname, p_email: c.email, p_ip_hash: ipHash,
  });
  if (r.error || r.data !== "ok") return fail(req, "server", M.server);

  const to = env("BETA_NOTIFY_EMAIL") || env("GMAIL_USER");
  // 信也要寄：直接按回覆就能回給對方
  later(tell({ db, env, http: fetcher, mail, to }, { title: "聯絡表單有新訊息", body: "可以在信裡直接回覆。", open: "reports" }, notifyEmail(c), true)
    .catch((e) => console.error("contact-send 通知信寄不出去", e)));
  return json(req, { ok: true });
}
