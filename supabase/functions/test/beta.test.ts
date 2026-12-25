// 用 node 測捲字測試版的 Edge Function：node --test supabase/functions/test/
// 資料庫換成記憶體裡的假資料庫，行為照 supabase/21_測試版下載.sql 的函式。SQL 本身要在 Supabase 上測。
import { test } from "node:test";
import assert from "node:assert/strict";
import { checkName, checkSignup, SOURCES } from "../_shared/beta-rules.ts";
import { sha256 } from "../_shared/http.ts";
import { handle as signup, notifyEmail } from "../beta-signup/handler.ts";
import { handle as download } from "../beta-download/handler.ts";
import { addMonths, handle as admin, email as grantMail, playEmail, PLAY_LINK } from "../beta-admin/handler.ts";
import type { Db } from "../_shared/db.ts";

type App = { id: string; app: string; email: string; source: string; nickname: string; os: string; created_at: string; pro_granted_at: string | null; play_invited_at: string | null; ignored_at: string | null; signups: number };
type Tok = { hash: string; app: string; os: string; expires: number; used: number | null };
function fakeDb(opts: { users?: Record<string, string>; storage?: boolean } = {}) {
  const s = { apps: [] as App[], tokens: [] as Tok[], hits: [] as string[], ents: [] as { user: string; expires: string }[], signed: [] as unknown[][] };
  const users = opts.users ?? {};
  const pub = ({ signups: _, ...r }: App) => r;
  const db: Db = {
    async rpc(fn, a: any = {}) {
      const ok = (data: unknown) => ({ data, error: null });
      switch (fn) {
        case "beta_rate_hit": {
          const n = s.hits.filter((h) => h === a.p_ip_hash + a.p_kind).length;
          if (n >= a.p_limit) return ok(false);
          s.hits.push(a.p_ip_hash + a.p_kind); return ok(true);
        }
        case "beta_signup": {
          const app = a.p_app ?? "juango";
          let r = s.apps.find((x) => x.app === app && x.email === a.p_email);
          const fresh = !r;
          if (r) Object.assign(r, { source: a.p_source, nickname: a.p_nickname, os: a.p_os, signups: r.signups + 1 });
          else s.apps.push(r = { id: crypto.randomUUID(), app, email: a.p_email, source: a.p_source, nickname: a.p_nickname, os: a.p_os,
                                 created_at: new Date(Date.now() + s.apps.length).toISOString(), pro_granted_at: null, play_invited_at: null, ignored_at: null, signups: 1 });
          s.tokens.push({ hash: a.p_token_hash, app: r.id, os: a.p_os, expires: Date.now() + a.p_minutes * 6e4, used: null });
          return ok(fresh ? "new" : "ok");
        }
        case "beta_use_token": {
          const t = s.tokens.find((x) => x.hash === a.p_token_hash);
          if (!t) return ok({ status: "invalid" });
          const app = s.apps.find((x) => x.id === t.app)?.app;
          if (t.used) return ok({ status: "used", app });
          if (t.expires < Date.now()) return ok({ status: "expired", app });
          t.used = Date.now(); return ok({ status: "ok", os: t.os, app });
        }
        case "beta_unuse_token": { const t = s.tokens.find((x) => x.hash === a.p_token_hash); if (t) t.used = null; return ok(null); }
        case "beta_list": return ok([...s.apps].sort((x, y) => y.created_at.localeCompare(x.created_at)).map(pub));
        case "beta_grant_lookup": {
          const r = s.apps.find((x) => x.id === a.p_id);
          return ok(r ? { ...pub(r), user_id: users[r.email] ?? null } : null);
        }
        case "beta_manual_claim": case "beta_mail_take": return ok(fn === "beta_mail_take" ? true : a.p_expires);
        case "beta_try_done": case "beta_mail_undo": return ok(null);
        case "beta_set_ignored": {
          const r = s.apps.find((x) => x.id === a.p_id);
          if (!r) return ok(null);
          r.ignored_at = a.p_ignored ? (r.ignored_at ?? new Date().toISOString()) : null;
          return ok(pub(r));
        }
        case "beta_sync_pro": {
          let n = 0;
          for (const r of s.apps) if (r.app === "juango" && !r.pro_granted_at && users[r.email]) { r.pro_granted_at = new Date().toISOString(); n++; }
          return ok(n);
        }
        case "beta_mark_invited": {
          const r = s.apps.find((x) => x.id === a.p_id && x.app === "juango" && x.os === "android");
          if (!r) return ok(null);
          r.play_invited_at ??= new Date().toISOString();
          return ok(pub(r));
        }
        case "beta_mark_granted": {
          const r = s.apps.find((x) => x.id === a.p_id)!;
          s.ents.push({ user: a.p_user, expires: a.p_expires });
          r.pro_granted_at ??= new Date().toISOString();
          return ok(pub(r));
        }
      }
      throw new Error("unknown rpc " + fn);
    },
    signedUpload: async () => null,
    removeFiles: async () => {},
    signedDownload: async (path, seconds, filename) => {
      s.signed.push([path, seconds, filename]);
      return opts.storage === false ? null : `https://store.test/sign/${path}?download=${filename}`;
    },
  };
  return { s, db };
}

const ENV = { BETA_LINGO_IPA_PATH: "LinGo-0.1.0.ipa", BETA_LINGO_APK_PATH: "LinGo-0.1.0.apk", BETA_SKIP_TURNSTILE: "1", PROMO_IP_SALT: "salt", BETA_IPA_PATH: "JuanGo-0.2.1.ipa", BETA_APK_PATH: "JuanGo-0.2.1.apk",
              BETA_ADMIN_KEY: "beta-admin-key-1234567890", REVENUECAT_SECRET_KEY: "sk_rc" };
const env = (extra: Record<string, string | undefined> = {}) => (k: string) => ({ ...ENV, ...extra } as Record<string, string | undefined>)[k];
const post = (fn: string, b: unknown, ip = "1.2.3.4", headers: Record<string, string> = {}) =>
  new Request(`https://x.test/${fn}`, { method: "POST", headers: { "content-type": "application/json", "x-forwarded-for": ip, origin: "https://howweichi.me", ...headers }, body: JSON.stringify(b) });
const good = { source: "instagram", email: " Student@Example.com ", nickname: " 小明 ", os: "ios", website: "", turnstile: "t" };
const PAGE = "https://howweichi.me/download/juango/";
const dl = (t: string, method = "GET") => new Request(`https://x.test/beta-download?t=${encodeURIComponent(t)}`, { method });
const KEY = { "x-admin-key": ENV.BETA_ADMIN_KEY };

test("測試版規則：跟官網 beta-api.js 一樣", () => {
  assert.equal(SOURCES.length, 12);
  assert.equal(checkName("一二三四五六七八九十一二三四五六七八九十"), "");
  assert.match(checkName("一二三四五六七八九十一二三四五六七八九十一"), /20/);
  assert.match(checkName("   "), /暱稱/);
  assert.match(checkName("<b>"), /</);
  assert.equal(checkName("😀".repeat(20)), "", "emoji 算一個字");
  assert.deepEqual(checkSignup(good), { source: "instagram", email: "student@example.com", nickname: "小明", os: "ios" });
  for (const [k, v] of [["source", "reddit"], ["email", "nope"], ["nickname", ""], ["os", "windows"]])
    assert.equal((checkSignup({ ...good, [k]: v }) as any).field, k);
});

test("beta-signup：成功回傳 30 分鐘的 token，資料庫只存雜湊；同 Email 再填是更新", async () => {
  const { s, db } = fakeDb();
  let r = await signup(post("beta-signup", good), db, env());
  assert.equal(r.status, 200);
  assert.equal(r.headers.get("access-control-allow-origin"), "https://howweichi.me");
  const d = await r.json();
  assert.equal(d.ok, true);
  assert.equal(d.expires_in, 1800);
  assert.match(d.token, /^[\w-]{43}$/);
  assert.equal(s.tokens[0].hash, await sha256(d.token));
  assert.ok(!JSON.stringify(s).includes(d.token), "token 本身不存");
  assert.equal(s.apps[0].email, "student@example.com");
  r = await signup(post("beta-signup", { ...good, email: "student@example.com", os: "android", nickname: "阿明" }), db, env());
  assert.equal(r.status, 200);
  assert.equal(s.apps.length, 1);
  assert.equal(s.apps[0].os, "android");
  assert.equal(s.apps[0].signups, 2);
  assert.equal(s.tokens.length, 2);
});

test("beta-signup：欄位錯誤回 invalid 和 field；隱藏欄位假裝成功", async () => {
  const { s, db } = fakeDb();
  for (const [k, v] of [["source", ""], ["email", "a@b"], ["nickname", "x".repeat(21)], ["os", ""]]) {
    const r = await signup(post("beta-signup", { ...good, [k]: v }), db, env());
    assert.equal(r.status, 400);
    const d = await r.json();
    assert.equal(d.error, "invalid");
    assert.equal(d.field, k);
    assert.ok(d.message);
  }
  const r = await signup(post("beta-signup", { ...good, website: "http://spam" }), db, env());
  assert.equal(r.status, 200);
  assert.ok((await r.json()).token);
  assert.equal(s.apps.length, 0);
  assert.equal((await (await signup(new Request("https://x.test/beta-signup", { method: "POST", body: "x" }), db, env())).json()).error, "invalid");
});

test("beta-signup：同一個 IP 每小時 10 次、Turnstile、沒設定 secret", async () => {
  const { db } = fakeDb();
  for (let i = 0; i < 10; i++) assert.equal((await signup(post("beta-signup", { ...good, email: `u${i}@example.com` }, "9.9.9.9"), db, env())).status, 200);
  let r = await signup(post("beta-signup", { ...good, email: "u10@example.com" }, "9.9.9.9"), db, env());
  assert.equal(r.status, 429);
  assert.equal((await r.json()).error, "rate");
  assert.equal((await signup(post("beta-signup", good, "8.8.8.8"), db, env())).status, 200, "別的 IP 不受影響");
  r = await signup(post("beta-signup", good, "7.7.7.7"), db, env({ BETA_SKIP_TURNSTILE: undefined, TURNSTILE_SECRET_KEY: "k" }),
    (async () => new Response(JSON.stringify({ success: false }))) as typeof fetch);
  assert.equal((await r.json()).error, "bot");
  r = await signup(post("beta-signup", good, "6.6.6.6"), db, env({ BETA_SKIP_TURNSTILE: undefined, TURNSTILE_SECRET_KEY: "k" }),
    (async () => new Response(JSON.stringify({ success: true }))) as typeof fetch);
  assert.equal(r.status, 200);
  r = await signup(post("beta-signup", good, "5.5.5.5"), db, env({ BETA_SKIP_TURNSTILE: undefined }));
  assert.equal((await r.json()).error, "config");
});

test("beta-download：第一次轉到 60 秒簽名網址，之後 used；過期、亂打", async () => {
  const { s, db } = fakeDb();
  const ios = (await (await signup(post("beta-signup", good), db, env())).json()).token;
  let r = await download(dl(ios, "HEAD"), db, env());
  assert.equal(s.tokens[0].used, null, "HEAD 不會用掉");
  r = await download(dl(ios), db, env());
  assert.equal(r.status, 302);
  assert.equal(r.headers.get("location"), "https://store.test/sign/JuanGo-0.2.1.ipa?download=JuanGo-0.2.1.ipa");
  assert.deepEqual(s.signed[0], ["JuanGo-0.2.1.ipa", 60, "JuanGo-0.2.1.ipa"]);
  assert.equal(r.headers.get("cache-control"), "no-store");
  r = await download(dl(ios), db, env());
  assert.equal(r.headers.get("location"), PAGE + "?link=used");

  const apk = (await (await signup(post("beta-signup", { ...good, email: "a@example.com", os: "android" }), db, env())).json()).token;
  r = await download(dl(apk), db, env());
  assert.match(r.headers.get("location")!, /JuanGo-0\.2\.1\.apk$/);

  const old = (await (await signup(post("beta-signup", { ...good, email: "b@example.com" }), db, env())).json()).token;
  s.tokens.at(-1)!.expires = Date.now() - 1;
  assert.equal((await download(dl(old), db, env())).headers.get("location"), PAGE + "?link=expired");
  assert.equal((await download(dl("x".repeat(43)), db, env())).headers.get("location"), PAGE + "?link=invalid");
  assert.equal((await download(dl("../../etc"), db, env())).headers.get("location"), PAGE + "?link=invalid");
  assert.equal((await download(new Request("https://x.test/beta-download"), db, env())).headers.get("location"), PAGE + "?link=invalid");
});

test("beta-download：Storage 出錯或沒設定安裝檔 → error，token 還能再用", async () => {
  const bad = fakeDb({ storage: false });
  const t = (await (await signup(post("beta-signup", good), bad.db, env())).json()).token;
  let r = await download(dl(t), bad.db, env());
  assert.equal(r.headers.get("location"), PAGE + "?link=error");
  assert.equal(bad.s.tokens[0].used, null);
  r = await download(dl(t), bad.db, env({ BETA_IPA_PATH: undefined }));
  assert.equal(r.headers.get("location"), PAGE + "?link=error");
  const good2 = fakeDb();
  good2.s.tokens = bad.s.tokens;
  assert.equal((await download(dl(t), good2.db, env())).status, 302, "修好之後同一個連結可以下載");
});

test("beta-admin：密碼、列表新的在前", async () => {
  const { db } = fakeDb();
  await signup(post("beta-signup", { ...good, email: "first@example.com" }), db, env());
  await signup(post("beta-signup", { ...good, email: "second@example.com" }), db, env());
  let r = await admin(post("beta-admin", { action: "list" }, "1.1.1.1", { "x-admin-key": "wrong" }), db, env(), null);
  assert.equal(r.status, 401);
  assert.equal((await r.json()).error, "unauthorized");
  r = await admin(post("beta-admin", { action: "list" }), db, env(), null);
  assert.equal(r.status, 401, "沒帶 key");
  r = await admin(post("beta-admin", { action: "list" }, "1.1.1.1", KEY), db, env({ BETA_ADMIN_KEY: undefined }), null);
  assert.equal((await r.json()).error, "config");
  r = await admin(post("beta-admin", { action: "list" }, "1.1.1.1", KEY), db, env(), null);
  const rows = (await r.json()).rows;
  assert.deepEqual(rows.map((x: any) => x.email), ["second@example.com", "first@example.com"]);
  assert.deepEqual(Object.keys(rows[0]).sort(), ["app", "created_at", "email", "id", "ignored_at", "nickname", "os", "play_invited_at", "pro_granted_at", "source"]);
  r = await admin(post("beta-admin", { action: "nope" }, "1.1.1.1", KEY), db, env(), null);
  assert.equal((await r.json()).error, "invalid");
});

test("beta-admin：同一個 IP 每小時 300 次，猜錯的也算", async () => {
  const { db } = fakeDb();
  for (let i = 0; i < 300; i++) await admin(post("beta-admin", { action: "list" }, "4.4.4.4", { "x-admin-key": "guess" + i }), db, env(), null);
  const r = await admin(post("beta-admin", { action: "list" }, "4.4.4.4", KEY), db, env(), null);
  assert.equal((await r.json()).error, "rate");
});

test("beta-admin grant：沒帳號、RevenueCat 失敗不標記、成功送 juango_pro 和寄信、再按不重送", async () => {
  const { s, db } = fakeDb({ users: { "student@example.com": "user-uuid-1" } });
  await signup(post("beta-signup", good), db, env());
  await signup(post("beta-signup", { ...good, email: "nologin@example.com" }), db, env());
  const [me, nologin] = s.apps;
  const calls: { url: string; init: any }[] = [];
  const rc = (status: number) => (async (url: string, init: any) => { calls.push({ url, init }); return new Response("{}", { status }); }) as typeof fetch;
  const mails: any[] = [];
  const mail = async (m: any) => { mails.push(m); };
  const grant = (id: unknown, e = env(), f = rc(201)) => admin(post("beta-admin", { action: "grant", id }, "1.1.1.1", KEY), db, e, mail, f);

  assert.equal((await (await grant("not-a-uuid")).json()).error, "not_found");
  assert.equal((await (await grant(crypto.randomUUID())).json()).error, "not_found");
  let r = await grant(nologin.id);
  assert.equal((await r.json()).error, "no_account");
  assert.equal(calls.length, 0);

  r = await grant(me.id, env({ REVENUECAT_SECRET_KEY: undefined }));
  assert.equal((await r.json()).error, "config");
  // 把範例文字當成金鑰存進去：不送出，直接回失敗
  r = await grant(me.id, env({ REVENUECAT_SECRET_KEY: "sk_…" }));
  assert.equal((await r.json()).error, "revenuecat");
  assert.equal(calls.length, 0);
  r = await grant(me.id, env(), rc(500));
  assert.equal(r.status, 502);
  assert.equal((await r.json()).error, "revenuecat");
  r = await grant(me.id, env(), (async () => { throw new Error("down"); }) as typeof fetch);
  assert.equal((await r.json()).error, "revenuecat");
  // RevenueCat 沒有這個人，也建立不了：只試一次，不標記
  calls.length = 0;
  r = await grant(me.id, env(), rc(404));
  assert.equal((await r.json()).error, "revenuecat");
  assert.equal(calls.length, 2);
  assert.equal(me.pro_granted_at, null);
  assert.equal(s.ents.length, 0);

  calls.length = 0;
  const before = Date.now();
  r = await grant(me.id);
  const d = await r.json();
  assert.equal(r.status, 200);
  assert.equal(d.ok, true);
  assert.ok(d.row.pro_granted_at);
  assert.equal(d.row.user_id, undefined, "不回傳 user id");
  assert.equal(d.mailed, true);
  assert.equal(calls[0].url, "https://api.revenuecat.com/v1/subscribers/user-uuid-1/entitlements/juango_pro/promotional");
  assert.equal(calls[0].init.headers.Authorization, "Bearer sk_rc");
  const end = JSON.parse(calls[0].init.body).end_time_ms;
  assert.ok(Math.abs(end - addMonths(before, 3)) < 5000, "三個月，跟 docs/帳號與資料庫管理.md 一樣");
  assert.equal(s.ents[0].user, "user-uuid-1");
  assert.equal(mails[0].to, "student@example.com");
  assert.match(mails[0].text, /小明/);

  calls.length = 0;
  r = await grant(me.id);
  assert.equal((await r.json()).already, true);
  assert.equal(calls.length, 0, "已經開過不會再送 RevenueCat");
  assert.equal(mails.length, 1);
});

test("beta-admin grant：RevenueCat 還沒有這個人，先建立再送，到期日不變", async () => {
  const { s, db } = fakeDb({ users: { "student@example.com": "u1" } });
  await signup(post("beta-signup", good), db, env());
  const calls: string[] = [], ends: number[] = [];
  let known = false;
  const f = (async (url: string, init: any) => {
    calls.push(`${init.method ?? "GET"} ${url.split("/v1/")[1]}`);
    if (!init.method) { known = true; return new Response("{}", { status: 201 }); }
    ends.push(JSON.parse(init.body).end_time_ms);
    return new Response("{}", { status: known ? 201 : 404 });
  }) as typeof fetch;
  const d = await (await admin(post("beta-admin", { action: "grant", id: s.apps[0].id }, "1.1.1.1", KEY), db, env(), async () => {}, f)).json();
  assert.equal(d.ok, true);
  assert.deepEqual(calls, ["POST subscribers/u1/entitlements/juango_pro/promotional", "GET subscribers/u1", "POST subscribers/u1/entitlements/juango_pro/promotional"]);
  assert.equal(ends[0], ends[1]);
  assert.equal(s.ents.length, 1);
});

test("beta-admin grant：信寄不出去，Pro 還是開好；三個月怎麼算", async () => {
  const { s, db } = fakeDb({ users: { "student@example.com": "u1" } });
  await signup(post("beta-signup", good), db, env());
  const f = (async () => new Response("{}", { status: 201 })) as typeof fetch;
  const r = await admin(post("beta-admin", { action: "grant", id: s.apps[0].id }, "1.1.1.1", KEY), db, env(),
    async () => { throw new Error("smtp"); }, f);
  const d = await r.json();
  assert.equal(d.ok, true);
  assert.equal(d.mailed, false);
  const at = (iso: string) => Date.parse(iso);
  assert.equal(addMonths(at("2026-11-25T06:00:00Z"), 3), at("2027-02-25T06:00:00Z"));
  assert.equal(addMonths(at("2026-11-30T06:00:00Z"), 3), at("2027-02-28T06:00:00Z"), "跟 Postgres 一樣停在月底");
  assert.equal(addMonths(at("2027-12-31T00:00:00Z"), 2), at("2028-02-29T00:00:00Z"));
  assert.match(grantMail("小明").text, /3 個月/);
});

test("CORS：預檢允許 content-type 和 x-admin-key", async () => {
  const { db } = fakeDb();
  for (const h of [signup, admin]) {
    const r = await (h as any)(new Request("https://x.test/f", { method: "OPTIONS", headers: { origin: "http://localhost:4173" } }), db, env(), null);
    assert.equal(r.status, 204);
    assert.equal(r.headers.get("access-control-allow-origin"), "http://localhost:4173");
    const allow = r.headers.get("access-control-allow-headers")!.split(/,\s*/);
    for (const k of ["content-type", "x-admin-key", "apikey", "authorization"]) assert.ok(allow.includes(k), k);
  }
  const err = await admin(post("beta-admin", { action: "list" }), db, env(), null);
  assert.ok(err.headers.get("access-control-allow-origin"), "錯誤回應也帶 CORS，瀏覽器才讀得到 error");
});

test("beta-signup：第一次申請寄信通知開發者，同 Email 再填不寄；寄不出去照樣成功", async () => {
  const { db } = fakeDb();
  const mails: any[] = [], jobs: Promise<unknown>[] = [];
  const mail = async (m: any) => { mails.push(m); };
  const later = (p: Promise<unknown>) => { jobs.push(p); };
  const go = (b: unknown, e = env({ GMAIL_USER: "dev@example.com" }), m: any = mail) =>
    signup(post("beta-signup", b), db, e, fetch, m, later);

  assert.equal((await go(good)).status, 200);
  await Promise.all(jobs);
  assert.equal(mails.length, 1);
  assert.equal(mails[0].to, "dev@example.com", "沒設 BETA_NOTIFY_EMAIL 就寄到 GMAIL_USER");
  assert.match(mails[0].subject, /小明.*iPhone/);
  assert.match(mails[0].text, /student@example\.com/);
  assert.match(mails[0].text, /Instagram/);
  assert.match(mails[0].text, /本機後台/);

  await go({ ...good, os: "android" });
  await Promise.all(jobs);
  assert.equal(mails.length, 1, "同 Email 再填（拿新的下載連結）不再寄");

  await go({ ...good, email: "b@example.com" }, env({ GMAIL_USER: "dev@example.com", BETA_NOTIFY_EMAIL: "me@example.com" }));
  await Promise.all(jobs);
  assert.equal(mails[1].to, "me@example.com");

  const r = await go({ ...good, email: "c@example.com" }, env({ GMAIL_USER: "dev@example.com" }), async () => { throw new Error("smtp"); });
  assert.equal(r.status, 200, "通知信寄不出去不影響申請");
  await Promise.allSettled(jobs);
  assert.equal((await signup(post("beta-signup", { ...good, email: "d@example.com" }), db, env(), fetch, null)).status, 200, "沒設 Gmail 也能申請");
});

test("通知信：暱稱會轉義", () => {
  const m = notifyEmail({ source: "friend", email: "a@b.co", nickname: "a&b", os: "android" });
  assert.match(m.html, /a&amp;b/);
  assert.match(m.text, /朋友或同學/);
  assert.match(m.subject, /Android/);
});

test("beta-admin：BETA_ADMIN_KEY 太短或沒設，訊息講清楚是哪個", async () => {
  const { db } = fakeDb();
  let d = await (await admin(post("beta-admin", { action: "list" }, "1.1.1.1", { "x-admin-key": "short" }), db, env({ BETA_ADMIN_KEY: "short" }), null)).json();
  assert.equal(d.error, "config");
  assert.match(d.message, /BETA_ADMIN_KEY 太短.*5 個字元/);
  d = await (await admin(post("beta-admin", { action: "list" }, "1.1.1.1", KEY), db, env({ BETA_ADMIN_KEY: undefined }), null)).json();
  assert.match(d.message, /缺少 BETA_ADMIN_KEY/);
});

const LINGO_PAGE = "https://howweichi.me/download/lingo/";

test("零記：同一個 Email 兩個 App 分開存，下載給零記的檔案、轉回零記的頁面", async () => {
  const { s, db } = fakeDb();
  await signup(post("beta-signup", good), db, env());
  const sent: any[] = [];
  const t = (await (await signup(post("beta-signup", { ...good, app: "lingo", os: "android" }), db, env({ GMAIL_USER: "dev@example.com" }), fetch,
    async (m) => { sent.push(m); }, (p) => p)).json()).token;
  assert.deepEqual(s.apps.map((x) => x.app), ["juango", "lingo"]);
  assert.match(sent[0].subject, /^零記測試版新申請/);
  assert.ok(!sent[0].text.includes("開 Pro"));
  let r = await download(dl(t), db, env());
  assert.match(r.headers.get("location")!, /LinGo-0\.1\.0\.apk/);
  r = await download(dl(t), db, env());
  assert.equal(r.headers.get("location"), `${LINGO_PAGE}?link=used`);
});

test("零記：亂打的 app 擋掉；查不到 token 時照網址的 app 轉回；沒設路徑不會給捲字的檔案", async () => {
  const { s, db } = fakeDb();
  assert.equal((await signup(post("beta-signup", { ...good, app: "other" }), db, env())).status, 400);
  assert.equal(s.apps.length, 0);
  let r = await download(new Request("https://x.test/beta-download?t=bad&app=lingo"), db, env());
  assert.equal(r.headers.get("location"), `${LINGO_PAGE}?link=invalid`);
  const t = (await (await signup(post("beta-signup", { ...good, app: "lingo" }), db, env())).json()).token;
  r = await download(dl(t), db, env({ BETA_LINGO_IPA_PATH: undefined }));
  assert.equal(r.headers.get("location"), `${LINGO_PAGE}?link=error`);
  assert.equal(s.signed.length, 0);
  assert.equal(s.tokens[0].used, null, "token 還能再用");
});

test("零記：後台列得出來，但不能開捲字 Pro", async () => {
  const { s, db } = fakeDb({ users: { "student@example.com": "11111111-1111-1111-1111-111111111111" } });
  await signup(post("beta-signup", { ...good, app: "lingo" }), db, env());
  const list = await (await admin(post("beta-admin", { action: "list" }, "1.1.1.1", KEY), db, env(), null)).json();
  assert.equal(list.rows[0].app, "lingo");
  let called = 0;
  s.apps[0].id = "22222222-2222-2222-2222-222222222222";
  const r = await admin(post("beta-admin", { action: "grant", id: s.apps[0].id }, "1.1.1.1", KEY), db, env(), null,
    (async () => { called++; return new Response("{}"); }) as typeof fetch);
  assert.equal(r.status, 400);
  assert.match((await r.json()).message, /零記/);
  assert.equal(called, 0);
  assert.equal(s.ents.length, 0);
});

test("beta-admin invite：只寄 Android 捲字；寄信帶 replyTo 和範本內容；寄失敗不記錄；成功記一次，再按不重寄；合作段落預設不附", async () => {
  const { s, db } = fakeDb();
  await signup(post("beta-signup", { ...good, os: "android", email: "droid@example.com" }), db, env());
  await signup(post("beta-signup", { ...good, email: "iphone@example.com" }), db, env());
  await signup(post("beta-signup", { ...good, app: "lingo", os: "android", email: "lg@example.com" }), db, env());
  await signup(post("beta-signup", { ...good, os: "android", email: "plain@example.com" }), db, env());
  const [droid, iphone, lg, plain] = s.apps;
  const sent: any[] = [];
  const mail = async (m: any) => { sent.push(m); };
  const inv = (id: unknown, e = env(), mm: any = mail, collab?: boolean) =>
    admin(post("beta-admin", { action: "invite", id, collab }, "1.1.1.1", KEY), db, e, mm);

  assert.equal((await (await inv("not-a-uuid")).json()).error, "not_found");
  assert.equal((await (await inv(iphone.id)).json()).error, "invalid", "iPhone 不寄 Play 信");
  assert.equal((await (await inv(lg.id)).json()).error, "invalid", "零記不寄捲字的信");
  assert.equal((await (await inv(droid.id, env(), null)).json()).error, "config", "沒有 Brevo 就講清楚");
  let r = await inv(droid.id, env(), (async () => { throw new Error("brevo down"); }) as any);
  assert.equal((await r.json()).error, "mail");
  assert.equal(droid.play_invited_at, null, "寄不出去不記錄，可以再按");

  r = await inv(droid.id, env(), mail, true);
  const d = await r.json();
  assert.equal(d.ok, true);
  assert.equal(d.mailed, true);
  assert.ok(droid.play_invited_at, "寄成功才記錄");
  assert.equal(sent.length, 1);
  assert.equal(sent[0].to, "droid@example.com");
  assert.equal(sent[0].replyTo, "contact@howweichi.me", "回覆要回到收信的地方");
  assert.match(sent[0].text, /小明 你好/);
  assert.match(sent[0].text, /droid@example\.com/);
  assert.ok(sent[0].text.includes(PLAY_LINK));
  assert.ok(sent[0].text.includes("合作"), "勾選才附合作段落");

  r = await inv(droid.id, env(), mail);
  assert.equal((await r.json()).already, true);
  assert.equal(sent.length, 1, "再按不重寄");
  assert.ok(sent[0].text.includes("加進測試名單了") && !sent[0].text.includes("groups.google.com"), "沒設群組就是原本的信");

  await inv(plain.id, env(), mail);
  assert.equal(sent.length, 2);
  assert.equal(sent[1].text.includes("合作"), false, "預設不附合作段落");
  assert.equal(sent[1].text.includes("howweichi.co"), true);
  assert.ok(sent[1].text.includes("https://www.instagram.com/howweichi.co"), "純文字版也附 IG 網址");
  assert.ok(sent[1].html.includes('href="https://www.instagram.com/howweichi.co"'), "HTML 版 IG 可以點");
});

test("playEmail：昵稱和 Email 會轉義", () => {
  const m = playEmail("A&B", "x@y.test", false);
  assert.ok(m.html.includes("A&amp;B"));
  assert.doesNotMatch(m.html, /<script/);
});

test("beta-admin 後台整理：忽略擋寄信和開 Pro、取消忽略恢復；標記已寄不寄信；同步 Pro 不寄信", async () => {
  const { s, db } = fakeDb({ users: { "pro@example.com": "user-1" } });
  await signup(post("beta-signup", { ...good, os: "android", email: "droid@example.com" }), db, env());
  await signup(post("beta-signup", { ...good, email: "pro@example.com" }), db, env());
  const [droid, pro] = s.apps;
  const sent: any[] = [];
  const mail = async (m: any) => { sent.push(m); };
  const act = (body: object, mm: any = mail) => admin(post("beta-admin", body, "1.1.1.1", KEY), db, env(), mm, (async () => new Response("{}", { status: 201 })) as typeof fetch);

  let d = await (await act({ action: "ignore", id: droid.id, ignored: true })).json();
  assert.equal(d.ok, true);
  assert.ok(droid.ignored_at);
  assert.equal((await (await act({ action: "invite", id: droid.id })).json()).error, "invalid", "忽略的不能寄信");
  assert.equal(sent.length, 0);
  d = await (await act({ action: "ignore", id: droid.id, ignored: false })).json();
  assert.equal(droid.ignored_at, null, "取消忽略");

  d = await (await act({ action: "mark_sent", id: droid.id })).json();
  assert.equal(d.mailed, false);
  assert.ok(droid.play_invited_at, "標記已寄");
  assert.equal(sent.length, 0, "標記不寄信");
  assert.equal((await (await act({ action: "mark_sent", id: pro.id })).json()).error, "invalid", "iPhone 不能標記");

  d = await (await act({ action: "sync_pro" })).json();
  assert.equal(d.updated, 1);
  assert.ok(pro.pro_granted_at, "同步 Pro");
  assert.equal(sent.length, 0, "同步不寄信");
  assert.equal((await (await act({ action: "ignore", id: "not-a-uuid", ignored: true })).json()).error, "not_found");
});

test("封測信：設了 PLAY_GROUP 先請對方加入群組、不說已加進名單；格式不對就當沒設", async () => {
  const { groupUrl, playEmail } = await import("../_shared/play-mail.ts");
  const url = (v?: string) => groupUrl(() => v);
  assert.equal(url(" juango-test@googlegroups.com "), "https://groups.google.com/g/juango-test/about");
  for (const bad of [undefined, "", "juango-test", "a@example.com", "a/b@googlegroups.com", "a@googlegroups.com.evil.tw"]) assert.equal(url(bad), null);
  const m = playEmail("<小明>", "a@example.com", false, url("juango-test@googlegroups.com"));
  for (const t of [m.text, m.html]) {
    assert.ok(t.indexOf("https://groups.google.com/g/juango-test") > 0 && t.indexOf("https://groups.google.com/g/juango-test") < t.indexOf(PLAY_LINK), "群組在前面");
    assert.ok(!t.includes("加進測試名單"));
  }
  assert.ok(!m.subject.includes("已加入測試名單") && m.html.includes("&lt;小明&gt;"));
});
