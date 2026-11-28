// 用 node 測官網聯絡表單：node --test supabase/functions/test/
// 資料庫換成記憶體裡的假資料。SQL 本身（23_聯絡表單.sql）要在 Supabase 上測。
import { test } from "node:test";
import assert from "node:assert/strict";
import { checkContact } from "../_shared/contact-rules.ts";
import { handle, LIMIT_PER_HOUR, notifyEmail } from "../contact-send/handler.ts";
import { brevo, CONTACT_FROM } from "../_shared/brevo.ts";
import type { Db } from "../_shared/db.ts";
import type { Mail } from "../_shared/mail-type.ts";

const GOOD = { topic: "bug", app: "juango", message: "打開背單字就閃退", nickname: "小明", email: " Ming@Example.com ", website: "", turnstile: "t" };
const ENV: Record<string, string> = { TURNSTILE_SECRET_KEY: "k", PROMO_IP_SALT: "salt", GMAIL_USER: "dev@example.com" };
const human = (async () => new Response(JSON.stringify({ success: true }))) as typeof fetch;
const robot = (async () => new Response(JSON.stringify({ success: false }))) as typeof fetch;

function setup() {
  const rows: Record<string, unknown>[] = [], sent: Parameters<Mail>[0][] = [];
  let hits = 0;
  const db = {
    async rpc(fn: string, a: any = {}) {
      if (fn === "beta_rate_hit") return { data: hits++ < a.p_limit, error: null };
      if (fn === "contact_send") { rows.push(a); return { data: "ok", error: null }; }
      throw new Error("unknown rpc " + fn);
    },
  } as unknown as Db;
  const mail: Mail = async (m) => { sent.push(m); };
  const send = (b: unknown, env = ENV, fetcher = human) =>
    handle(new Request("https://x/contact-send", { method: "POST", headers: { "content-type": "application/json", origin: "https://howweichi.me" }, body: JSON.stringify(b) }),
      db, (k) => env[k], fetcher, mail);
  return { rows, sent, send };
}

test("規則：整理資料，擋掉不合的欄位", () => {
  const ok = checkContact({ ...GOOD, message: "  第一行\r\n第二行\u0007  " });
  assert.ok(!("field" in ok));
  assert.equal(ok.email, "ming@example.com");
  assert.equal(ok.message, "第一行\n第二行");
  for (const [k, v] of [["topic", "x"], ["topic", "toString"], ["app", ""], ["message", "短"], ["message", "字".repeat(1001)], ["nickname", "<b>"], ["email", "no"]]) {
    const r = checkContact({ ...GOOD, [k]: v });
    assert.ok("field" in r, `${k}=${v}`);
    assert.equal(r.field, k);
  }
});

test("送出成功：存一筆、寄一封可以直接回覆的通知信", async () => {
  const { rows, sent, send } = setup();
  const res = await send(GOOD);
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { ok: true });
  assert.equal(rows.length, 1);
  assert.equal(rows[0].p_email, "ming@example.com");
  assert.equal(sent[0].to, "dev@example.com");
  assert.equal(sent[0].replyTo, "ming@example.com");
});

test("機器人、缺設定、超過次數、欄位錯都不會存", async () => {
  const { rows, sent, send } = setup();
  assert.equal((await send({ ...GOOD, website: "spam" })).status, 200);
  assert.equal((await send(GOOD, {})).status, 500);
  assert.equal((await send(GOOD, ENV, robot)).status, 403);
  assert.equal((await (await send({ ...GOOD, message: "" })).json()).field, "message");
  for (let i = 2; i < LIMIT_PER_HOUR; i++) await send({ ...GOOD, message: "" });
  assert.equal((await send(GOOD)).status, 429);
  assert.equal(rows.length, 0);
  assert.equal(sent.length, 0);
});

test("機器人檢查沒過時，回應帶原因", async () => {
  const { send } = setup();
  const bad = (async () => new Response(JSON.stringify({ success: false, "error-codes": ["invalid-input-secret"] }))) as typeof fetch;
  assert.match((await (await send(GOOD, ENV, bad)).json()).message, /（invalid-input-secret）/);
  assert.match((await (await send({ ...GOOD, turnstile: "" })).json()).message, /（no-token）/);
});

test("Brevo 金鑰：去掉多貼的空白和引號；被拒絕時只回報格式，不含金鑰", async () => {
  let sent = "";
  const deny = (async (_u: string, init: RequestInit) => {
    sent = (init.headers as Record<string, string>)["api-key"];
    return new Response('{"message":"Key not found"}', { status: 401 });
  }) as typeof fetch;
  const m = { to: "a@b.co", subject: "s", text: "t", html: "h" };
  await assert.rejects(brevo(() => ' "xkeysib-secretvalue"\n', deny)!(m), (e: Error) => {
    assert.match(e.message, /xkeysib- 開頭，長度 19）/);
    assert.ok(!e.message.includes("secretvalue"));
    return true;
  });
  assert.equal(sent, "xkeysib-secretvalue");
  await assert.rejects(brevo(() => "**********abc123", deny)!(m), /不是 xkeysib- 開頭，長度 16，含空白、星號或其他符號/);
});

test("通知信的 HTML 會跳脫使用者輸入", () => {
  const m = notifyEmail({ topic: "other", app: "web", message: "<img src=x>", nickname: "a&b", email: "a@b.co" });
  assert.ok(m.html.includes("&lt;img src=x&gt;") && m.html.includes("a&amp;b"));
});

test("Brevo：沒 key 不寄；有 key 用 no-reply 寄，回覆給填表單的人；失敗要丟錯", async () => {
  assert.equal(brevo(() => undefined), null);
  const calls: [string, RequestInit][] = [];
  let status = 201;
  const f = (async (url: string, init: RequestInit) => { calls.push([url, init]); return new Response("nope", { status }); }) as unknown as typeof fetch;
  const send = brevo((k) => k === "BREVO_API_KEY" ? "xkeysib-test" : undefined, f)!;
  const m = { to: "dev@example.com", subject: "s", text: "t", html: "<p>t</p>", replyTo: "a@b.co" };
  await send(m);
  const body = JSON.parse(calls[0][1].body as string);
  assert.equal(calls[0][0], "https://api.brevo.com/v3/smtp/email");
  assert.equal((calls[0][1].headers as Record<string, string>)["api-key"], "xkeysib-test");
  assert.equal(body.sender.email, "no-reply@howweichi.me");
  assert.deepEqual(body.to, [{ email: "dev@example.com" }]);
  assert.deepEqual(body.replyTo, { email: "a@b.co" });
  status = 401;
  await assert.rejects(send(m), /Brevo 401/);
});

test("聯絡我們的信用 contact@ 寄，不用 no-reply，BREVO_FROM 也蓋不掉", async () => {
  const bodies: any[] = [];
  const f = (async (_: string, init: RequestInit) => { bodies.push(JSON.parse(init.body as string)); return new Response("{}", { status: 201 }); }) as unknown as typeof fetch;
  const env = (k: string) => ({ BREVO_API_KEY: "xkeysib-test", BREVO_FROM: "no-reply@howweichi.me" } as Record<string, string>)[k];
  await brevo(env, f, "HowWeiChi 聯絡我們", CONTACT_FROM)!({ to: "dev@example.com", subject: "s", text: "t", html: "t" });
  assert.deepEqual(bodies[0].sender, { name: "HowWeiChi 聯絡我們", email: "contact@howweichi.me" });
});
