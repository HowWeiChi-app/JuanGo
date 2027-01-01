// 用 node 測活動的 Edge Function 邏輯：node --test supabase/functions/test/
// 資料庫換成記憶體裡的假資料庫，行為照 supabase/17_社群活動.sql 的函式。SQL 本身要在 Supabase 上測。
import { test } from "node:test";
import assert from "node:assert/strict";
import { parsePost, checkApplication } from "../_shared/rules.ts";
import { sha256 } from "../_shared/http.ts";
import { handle as stats } from "../promo-stats/handler.ts";
import { handle as apply } from "../promo-apply/handler.ts";
import { handle as claim } from "../promo-claim/handler.ts";
import { handle as send, email } from "../promo-send/handler.ts";
import type { Db } from "../_shared/db.ts";

type Claim = { id: string; email: string; post_url: string; app: string; status: string; token_hash?: string; expires?: number; platform?: string; pro_user?: string; pro_exp?: string };
function fakeDb(quota = 3) {
  const s = { quota, open: true, claims: [] as Claim[], codes: [] as { code: string; app: string; platform: string; by?: string }[], hits: [] as string[], uploads: [] as string[],
             users: [] as { id: string; email: string }[], pro: new Map<string, number>() };
  const used = () => s.claims.filter((c) => c.status !== "rejected").length;
  const db: Db = {
    async rpc(fn, a: any = {}) {
      const ok = (data: unknown) => ({ data, error: null });
      switch (fn) {
        case "promo_stats": return ok({ open: s.open, remaining: Math.max(0, s.quota - used()) });
        case "promo_rate_hit": {
          const n = s.hits.filter((h) => h === a.p_ip_hash + a.p_kind).length;
          if (n >= a.p_limit) return ok(false);
          s.hits.push(a.p_ip_hash + a.p_kind); return ok(true);
        }
        case "promo_apply":
          if (!s.open) return ok("closed");
          if (s.claims.some((c) => c.email === a.p_email.toLowerCase() || c.post_url === a.p_post_url)) return ok("duplicate");
          if (used() >= s.quota) return ok("closed");
          s.claims.push({ id: crypto.randomUUID(), email: a.p_email.toLowerCase(), post_url: a.p_post_url, app: a.p_app, status: "pending" });
          return ok("ok");
        case "promo_claim_lookup": {
          const c = s.claims.find((x) => x.token_hash === a.p_token_hash && ["sent", "redeemed"].includes(x.status));
          if (!c) return ok(null);
          const k = s.codes.find((x) => x.by === c.id);
          return ok({ id: c.id, app: c.app, status: c.status, expired: (c.expires ?? 0) < Date.now(), email: c.email, pro_expires_at: c.pro_exp ?? null, code: k?.code ?? null, platform: k?.platform ?? null });
        }
        case "promo_grant_pro": {   // 照 73_活動直接開Pro.sql
          const c = s.claims.find((x) => x.token_hash === a.p_token_hash && ["sent", "redeemed"].includes(x.status));
          if (!c) return ok({ error: "not_found" });
          if (c.status === "redeemed") return ok({ status: "granted", expires_at: c.pro_exp, already: true });
          if ((c.expires ?? 0) < Date.now()) return ok({ error: "expired" });
          if (c.app !== "juango") return ok({ error: "invalid" });
          const u = s.users.find((x) => x.email === a.p_email.trim().toLowerCase());
          if (!u) return ok({ error: "no_account" });
          if (s.claims.some((x) => x.pro_user === u.id && x.id !== c.id)) return ok({ error: "used_account" });
          const exp = Date.now() + 365 * 864e5;
          s.pro.set(u.id, Math.max(s.pro.get(u.id) ?? 0, exp));
          c.status = "redeemed"; c.pro_user = u.id; c.pro_exp = new Date(exp).toISOString();
          return ok({ status: "granted", expires_at: c.pro_exp, already: false });
        }
        case "promo_issue_code": {
          const c = s.claims.find((x) => x.id === a.p_claim_id)!;
          const mine = s.codes.find((x) => x.by === c.id);
          if (mine) return ok({ code: mine.code, platform: mine.platform, app: c.app, already: true });
          if (c.status !== "sent" || (c.expires ?? 0) < Date.now()) return ok(null);
          const k = s.codes.find((x) => !x.by && x.app === c.app && x.platform === a.p_platform);
          if (!k) return ok({ sold_out: true });
          k.by = c.id; c.status = "redeemed"; c.platform = a.p_platform;
          return ok({ code: k.code, platform: k.platform, app: c.app, already: false });
        }
        case "promo_approved": return ok(s.claims.filter((c) => c.status === "approved").map(({ id, email, app }) => ({ id, email, app })));
        case "promo_mark_sent": {
          const c = s.claims.find((x) => x.id === a.p_claim_id && x.status === "approved");
          if (!c) return ok(null);
          c.status = "sent"; c.token_hash = a.p_token_hash; c.expires = Date.now() + 30 * 864e5;
          return ok({ email: c.email, app: c.app });
        }
        case "promo_unsend": { const c = s.claims.find((x) => x.id === a.p_claim_id)!; c.status = "approved"; delete c.token_hash; return ok(null); }
        case "promo_cleanup": return ok([]);
      }
      throw new Error("unknown rpc " + fn);
    },
    signedUpload: async (path) => { s.uploads.push(path); return { url: "https://example.test/upload/" + path }; },
    removeFiles: async () => {},
  };
  return { s, db };
}

const env = (extra: Record<string, string> = {}) => (k: string) => ({ PROMO_SKIP_TURNSTILE: "1", PROMO_IP_SALT: "salt", ...extra })[k];
const post = (fn: string, b: unknown, ip = "1.2.3.4", headers: Record<string, string> = {}) =>
  new Request(`https://x.test/${fn}`, { method: "POST", headers: { "content-type": "application/json", "x-forwarded-for": ip, origin: "https://howweichi.me", ...headers }, body: JSON.stringify(b) });
const good = { step: "submit", email: "Student@Example.com", post_url: "instagram.com/p/DAbcdEFgh12/?igsh=x", platform: "instagram", likes: 20, views: 12000, app: "juango", device: "ios", agreed: true };

test("連結規則：其他平台的公開貼文也收，首頁、限動、官網擋掉", () => {
  assert.deepEqual(parsePost("https://www.tiktok.com/@a.b/video/7312345678901234567?is_from_webapp=1&_r=1&t=x"),
    { url: "https://www.tiktok.com/@a.b/video/7312345678901234567?is_from_webapp=1&_r=1", platform: "tiktok" });
  assert.equal((parsePost("youtu.be/AbCdEfGh123?si=zz") as any).url, "https://youtu.be/AbCdEfGh123");
  assert.equal((parsePost("https://www.dcard.tw/f/sh/p/255555555") as any).platform, "dcard");
  assert.equal((parsePost("https://blog.example.com/post/1") as any).platform, "other");
  assert.match((parsePost("https://www.facebook.com/") as any).error, /首頁/);
  assert.match((parsePost("https://www.facebook.com/stories/123") as any).error, /限時動態/);
  assert.match((parsePost("https://howweichi.me/free-year/") as any).error, /官網/);
  assert.equal((checkApplication({ ...good, post_url: "https://blog.example.com/post/1", platform: "dcard" }) as any).post_platform, "dcard");
  assert.equal((checkApplication({ ...good, post_url: "https://www.tiktok.com/@a/video/123456", platform: "dcard" }) as any).post_platform, "tiktok");
  assert.equal((checkApplication({ ...good, post_url: "https://blog.example.com/post/1", platform: "evil" }) as any).post_platform, "other");
});

test("連結規則：各平台分享出來的網址不誤擋", () => {
  const url = (s: string) => (parsePost(s) as { url?: string }).url;
  assert.equal(url("https://m.facebook.com/story.php?story_fbid=123&id=456"), "https://m.facebook.com/story.php?story_fbid=123&id=456");
  assert.equal(url("https://www.instagram.com/reels/DAbCdEf1234/"), "https://www.instagram.com/reel/DAbCdEf1234/");
  assert.equal(url("https://www.instagram.com/share/p/BAabc123xy"), "https://www.instagram.com/share/p/BAabc123xy", "分享短網址照原樣");
  assert.equal(url("https://www.threads.com/t/DAbCdEf1234"), "https://www.threads.com/t/DAbCdEf1234");
  assert.match(url("https://www.xiaohongshu.com/explore/65abc?xsec_token=AB")!, /xsec_token=AB/);
  assert.equal(url("一篇小红书笔记 http://xhslink.com/a/AbCd123，复制本条信息"), "https://xhslink.com/a/AbCd123");
  assert.equal(url("https://example.com/story/juango"), "https://example.com/story/juango");
});

test("連結規則：限動、一般貼文、Threads", () => {
  assert.match((parsePost("https://www.instagram.com/stories/a/123456/") as any).error, /限時動態/);
  assert.deepEqual(parsePost("instagram.com/reel/AbCdE12/"), { url: "https://www.instagram.com/reel/AbCdE12/", platform: "instagram" });
  assert.deepEqual(parsePost("https://www.instagram.com/some.user/p/AbCdE12"), { url: "https://www.instagram.com/p/AbCdE12/", platform: "instagram" });
  assert.equal((parsePost("https://threads.net/@a.b/post/C1a2b3") as any).platform, "threads");
  assert.ok("error" in parsePost("https://www.instagram.com/someone/"));
});

test("申請：門檻、勾選、數字都要再檢查", () => {
  assert.equal((checkApplication({ ...good, likes: 99, views: 9999 }) as any).field, "views");
  assert.equal((checkApplication({ ...good, agreed: "true" }) as any).field, "agree");
  assert.equal((checkApplication({ ...good, likes: "500" }) as any).field, "likes");
  assert.equal((checkApplication({ ...good, proof_path: "../../etc/passwd" }) as any).field, "proof");
  assert.equal((checkApplication(good) as any).email, "student@example.com");
});

test("promo-apply：成功、重複 Email、重複貼文、限動、沒達門檻", async () => {
  const { s, db } = fakeDb();
  let r = await apply(post("promo-apply", good), db, env());
  assert.equal(r.status, 200);
  assert.equal(r.headers.get("access-control-allow-origin"), "https://howweichi.me");
  r = await apply(post("promo-apply", { ...good, post_url: "https://www.instagram.com/p/Other123/" }, "5.5.5.5"), db, env());
  assert.equal(r.status, 409);
  r = await apply(post("promo-apply", { ...good, email: "b@example.com" }, "5.5.5.6"), db, env());
  assert.equal((await r.json()).error, "duplicate");
  r = await apply(post("promo-apply", { ...good, email: "c@example.com", post_url: "https://instagram.com/stories/x/123456/" }), db, env());
  assert.equal((await r.json()).field, "post");
  r = await apply(post("promo-apply", { ...good, email: "d@example.com", post_url: "https://instagram.com/p/Third12/", likes: 1, views: 1 }), db, env());
  assert.equal((await r.json()).field, "views");
  assert.equal(s.claims.length, 1);
});

test("promo-apply：同一個 IP 每小時 5 次、Turnstile、名額滿了", async () => {
  const { db, s } = fakeDb(100);
  for (let i = 0; i < 5; i++) await apply(post("promo-apply", { ...good, email: `u${i}@example.com`, post_url: `https://instagram.com/p/Post${i}xx/` }, "9.9.9.9"), db, env());
  let r = await apply(post("promo-apply", { ...good, email: "u9@example.com", post_url: "https://instagram.com/p/Post9xx/" }, "9.9.9.9"), db, env());
  assert.equal(r.status, 429);
  r = await apply(post("promo-apply", { ...good, email: "t@example.com", turnstile: "x" }, "8.8.8.8"), db, env({ PROMO_SKIP_TURNSTILE: "", TURNSTILE_SECRET_KEY: "k" }),
    (async () => new Response(JSON.stringify({ success: false }))) as typeof fetch);
  assert.equal((await r.json()).error, "bot");
  s.quota = s.claims.length;
  r = await apply(post("promo-apply", { ...good, email: "z@example.com", post_url: "https://instagram.com/p/Zzzzz1/" }, "7.7.7.7"), db, env());
  assert.equal((await r.json()).error, "closed");
  const st = await (await stats(new Request("https://x.test/promo-stats"), db)).json();
  assert.deepEqual(st, { remaining: 0, open: false });
});

test("promo-apply：截圖只收圖片、5MB 以內，路徑由伺服器決定", async () => {
  const { db } = fakeDb();
  let r = await apply(post("promo-apply", { step: "proof", type: "image/png", size: 1000 }), db, env());
  const d = await r.json();
  assert.match(d.path, /^\d{6}\/[0-9a-f-]{36}\.png$/);
  assert.equal((checkApplication({ ...good, proof_path: d.path }) as any).proof_path, d.path);
  r = await apply(post("promo-apply", { step: "proof", type: "application/pdf", size: 1000 }), db, env());
  assert.equal(r.status, 400);
  r = await apply(post("promo-apply", { step: "proof", type: "image/jpeg", size: 6e6 }), db, env());
  assert.equal(r.status, 400);
});

test("promo-send → promo-claim：用 Email 對到帳號直接開 Pro，同一個連結再按是同一筆", async () => {
  const { s, db } = fakeDb();
  await apply(post("promo-apply", good), db, env());
  s.claims[0].status = "approved";
  const mails: any[] = [];
  const fakeMail = async (m: any) => { mails.push(m); };
  const admin = { "x-admin-secret": "a-very-long-admin-secret-123" };
  let r = await send(post("promo-send", { action: "send" }, "1.1.1.1", { "x-admin-secret": "wrong" }), db, env({ PROMO_ADMIN_SECRET: "a-very-long-admin-secret-123" }), fakeMail);
  assert.equal(r.status, 403);
  r = await send(post("promo-send", { action: "send" }, "1.1.1.1", admin), db, env({ PROMO_ADMIN_SECRET: "a-very-long-admin-secret-123" }), fakeMail);
  assert.deepEqual((await r.json()).sent, [s.claims[0].id]);
  assert.equal(mails[0].to, "student@example.com");
  const token = mails[0].text.match(/redeem\/\?t=([\w-]+)/)[1];
  assert.equal(s.claims[0].token_hash, await sha256(token));
  assert.ok(!JSON.stringify(s.claims).includes(token), "token 本身不存");

  let c = await (await claim(post("promo-claim", { token, peek: true }), db, env())).json();
  assert.deepEqual(c, { status: "fresh", app: "juango", email: "student@example.com" });
  // 還沒登入過捲字：不消耗連結
  r = await claim(post("promo-claim", { token, email: "student@example.com" }), db, env());
  assert.equal(r.status, 409);
  c = await r.json();
  assert.equal(c.error, "no_account"); assert.equal(c.field, "email");
  assert.equal(s.claims[0].status, "sent");
  // 填錯格式
  c = await (await claim(post("promo-claim", { token, email: "not-an-email" }), db, env())).json();
  assert.equal(c.error, "invalid"); assert.equal(c.field, "email");
  // 用另一個 Email 登入的帳號也可以（大小寫、空白不影響）
  s.users.push({ id: "u-app", email: "app.login@example.com" });
  c = await (await claim(post("promo-claim", { token, email: "  App.Login@example.com " }), db, env())).json();
  assert.equal(c.status, "granted"); assert.equal(c.already, false);
  const days = (Date.parse(c.expires_at) - Date.now()) / 864e5;
  assert.ok(days > 364 && days <= 366, "一年");
  assert.equal(s.claims[0].status, "redeemed"); assert.equal(s.claims[0].pro_user, "u-app");
  // 再按一次、再打開：回傳同一筆，不會再加時間
  const again = await (await claim(post("promo-claim", { token, email: "someone.else@example.com" }), db, env())).json();
  assert.deepEqual(again, { status: "granted", app: "juango", expires_at: c.expires_at, already: true });
  const peek = await (await claim(post("promo-claim", { token, peek: true }), db, env())).json();
  assert.equal(peek.status, "granted"); assert.equal(peek.expires_at, c.expires_at);
  const bad = await claim(post("promo-claim", { token: "x".repeat(43) }), db, env());
  assert.equal(bad.status, 404);
});

test("promo-claim：過期、同一個帳號領第二次；寄信失敗會退回 approved", async () => {
  const { s, db } = fakeDb();
  s.users.push({ id: "u1", email: "a@x.co" });
  s.claims.push({ id: crypto.randomUUID(), email: "a@x.co", post_url: "u1", app: "juango", status: "sent", token_hash: await sha256("t".repeat(43)), expires: Date.now() - 1 });
  s.claims.push({ id: crypto.randomUUID(), email: "b@x.co", post_url: "u2", app: "juango", status: "redeemed", token_hash: await sha256("r".repeat(43)), pro_user: "u1", pro_exp: new Date().toISOString() });
  s.claims.push({ id: crypto.randomUUID(), email: "c@x.co", post_url: "u3", app: "juango", status: "sent", token_hash: await sha256("s".repeat(43)), expires: Date.now() + 1e6 });
  assert.equal((await (await claim(post("promo-claim", { token: "t".repeat(43), email: "a@x.co" }), db, env())).json()).error, "expired");
  assert.equal((await (await claim(post("promo-claim", { token: "t".repeat(43), peek: true }), db, env())).json()).error, "expired");
  const r = await (await claim(post("promo-claim", { token: "s".repeat(43), email: "a@x.co" }), db, env())).json();
  assert.equal(r.error, "used_account"); assert.match(r.message, /領取過/);
  assert.equal(s.claims[2].status, "sent");
  s.claims.push({ id: crypto.randomUUID(), email: "d@x.co", post_url: "u4", app: "juango", status: "approved" });
  const m = await send(post("promo-send", { action: "send" }, "1.1.1.1", { "x-admin-secret": "a-very-long-admin-secret-123" }),
    db, env({ PROMO_ADMIN_SECRET: "a-very-long-admin-secret-123" }), async () => { throw new Error("SMTP 535"); });
  assert.equal((await m.json()).failed.length, 1);
  assert.equal(s.claims[3].status, "approved");
});

test("Email 範本有 App 名稱和連結", () => {
  const m = email("lingo", "https://howweichi-app.github.io/redeem/?t=abc");
  assert.equal(m.subject, "【零記 LinGo】一年期 Pro 啟用通知");
  assert.ok(m.text.includes("https://howweichi-app.github.io/redeem/?t=abc"));
  assert.ok(!/兌換碼|App Store|Google Play|續訂/.test(m.text + m.html), "不再提商店兌換和續訂");
  assert.match(m.text, /登入捲字所用的 Email/); assert.match(m.text, /不會扣款/);
});

test("CORS 預檢", async () => {
  const { db } = fakeDb();
  const r = await apply(new Request("https://x.test/promo-apply", { method: "OPTIONS", headers: { origin: "http://localhost:4173" } }), db, env());
  assert.equal(r.status, 204);
  assert.equal(r.headers.get("access-control-allow-origin"), "http://localhost:4173");
});
