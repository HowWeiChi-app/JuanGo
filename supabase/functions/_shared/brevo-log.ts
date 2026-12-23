// Brevo 的寄信紀錄：後台看一個人有沒有收到信、誰收不到、今天還能寄幾封。只讀，不寄信。不依賴 Deno，node 也能測。
import type { Env } from "./http.ts";

/** got 收到了、failed 沒收到（why 是原因）、sending 還沒有結果 */
export type Letter = { email: string; subject: string; at: string; state: "got" | "failed" | "sending"; why?: string };
type Event = { email?: string; subject?: string; date?: string; event?: string; reason?: string; messageId?: string };

const GOT = new Set(["delivered", "opened", "clicks", "loadedByProxy", "unsubscribed", "spam"]);
const FAILED = new Set(["bounces", "hardBounces", "softBounces", "blocked", "invalid", "error"]);

/** 退信的英文原因 → 一句看得懂的話 */
export function why(event: string, reason = ""): string {
  if (/storage space|over ?quota|mailbox (is )?full|\b[45]\.2\.2\b/i.test(reason)) return "收件人信箱已滿";
  if (event === "invalid" || /does not exist|no such user|user unknown|unknown user|invalid recipient|\b5\.1\.[0-3]\b/i.test(reason)) return "信箱不存在，地址可能有誤";
  if (event === "blocked") return "曾經退信，Brevo 已停止寄送";
  if (/spam|policy|blocked|blacklist|\b5\.7\.\d+\b/i.test(reason)) return "遭收件伺服器拒收";
  const text = reason.replace(/\s+/g, " ").trim();
  return "遭退信" + (text ? "：" + text.slice(0, 160) : "，原因不明");
}

/** 一封信會有好幾筆事件，合成一筆，新的在前。主旨裡的驗證碼拿掉：後台不需要看到 */
export function letters(events: Event[]): Letter[] {
  const by = new Map<string, Event[]>();
  for (const e of events) {
    if (!e.email || !e.date || Number.isNaN(Date.parse(e.date))) continue;
    const id = (e.messageId ?? e.date) + e.email;
    by.set(id, [...(by.get(id) ?? []), e]);
  }
  return [...by.values()].map((list): Letter => {
    const times = list.map((e) => Date.parse(e.date!));
    const bad = list.find((e) => FAILED.has(e.event ?? ""));
    const state = list.some((e) => GOT.has(e.event ?? "")) ? "got" : bad ? "failed" : "sending";
    return {
      email: list[0].email!, at: new Date(Math.min(...times)).toISOString(), state,
      subject: (list.find((e) => e.subject)?.subject ?? "").replace(/[：:，,]?\s*\d{6}(?!\d)/g, "").trim(),
      ...(state === "failed" ? { why: why(bad!.event!, bad!.reason) } : {}),
    };
  }).sort((a, b) => b.at.localeCompare(a.at));
}

/** 最近一封沒收到的人，一人一筆；後來又收到的不算 */
export function unreachable(all: Letter[]): Letter[] {
  const seen = new Set<string>();
  return all.filter((l) => {
    const who = l.email.toLowerCase();
    if (l.state === "sending" || seen.has(who)) return false;
    seen.add(who);
    return l.state === "failed";
  });
}

/** 讀 Brevo。讀不到回 null，後台其他內容照樣顯示 */
async function get(env: Env, fetcher: typeof fetch, path: string): Promise<Record<string, unknown> | null> {
  const key = env("BREVO_API_KEY")?.trim().replace(/^["']+|["']+$/g, "");
  if (!key) return null;
  try {
    const res = await fetcher("https://api.brevo.com/v3/" + path, { headers: { "api-key": key, accept: "application/json" }, signal: AbortSignal.timeout(8000) });
    if (!res.ok) { console.error("Brevo 紀錄", res.status); return null; }
    return await res.json();
  } catch (e) {
    console.error("Brevo 紀錄連不上", e instanceof Error ? e.name : "");
    return null;
  }
}

export async function mailTo(env: Env, fetcher: typeof fetch, email: string): Promise<Letter[] | null> {
  const r = await get(env, fetcher, `smtp/statistics/events?days=30&limit=300&sort=desc&email=${encodeURIComponent(email)}`);
  return r && letters((r.events as Event[] | undefined) ?? []).slice(0, 10);
}

/** 今天還能寄幾封，和這兩天收不到信的人 */
export async function mailHealth(env: Env, fetcher: typeof fetch): Promise<{ left: number | null; failed: Letter[] | null }> {
  const [account, events] = await Promise.all([get(env, fetcher, "account"), get(env, fetcher, "smtp/statistics/events?days=2&limit=2500&sort=desc")]);
  const plan = ((account?.plan as { type?: string; credits?: number }[] | undefined) ?? []).find((p) => p.type !== "sms");
  return { left: typeof plan?.credits === "number" ? plan.credits : null, failed: events && unreachable(letters((events.events as Event[] | undefined) ?? [])) };
}
