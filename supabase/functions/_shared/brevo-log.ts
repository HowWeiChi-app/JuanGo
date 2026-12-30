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

/** Brevo 免費方案一天能寄的封數。帳號那支 API 這把金鑰讀不到（403），剩幾封用這個減今天寄的；換方案要改 */
export const DAILY_LIMIT = 300;
const DAY = 86_400_000, taipei = (t: number) => new Date(t + 8 * 3_600_000).toISOString().slice(0, 10);

/** 最近 14 天每天寄幾封、幾封沒收到（台灣日期，含沒寄的日子） */
export function daily(all: Letter[], now = Date.now()): { day: string; n: number; failed: number }[] {
  return Array.from({ length: 14 }, (_, i) => {
    const day = taipei(now - (13 - i) * DAY), mine = all.filter((l) => taipei(Date.parse(l.at)) === day);
    return { day, n: mine.length, failed: mine.filter((l) => l.state === "failed").length };
  });
}

/** 今天還能寄幾封、這兩天收不到信的人、每天寄幾封。一次最多讀 2500 筆，讀滿時較早的日子可能不完整，不列 */
export async function mailHealth(env: Env, fetcher: typeof fetch, now = Date.now()): Promise<{ left: number | null; failed: Letter[] | null; daily: { day: string; n: number; failed: number }[] | null }> {
  const r = await get(env, fetcher, "smtp/statistics/events?days=14&limit=2500&sort=desc");
  if (!r) return { left: null, failed: null, daily: null };
  const events = (r.events as Event[] | undefined) ?? [], all = letters(events), days = daily(all, now);
  const first = events.length >= 2500 && all.length ? taipei(Math.min(...all.map((l) => Date.parse(l.at)))) : "";
  return {
    left: Math.max(0, DAILY_LIMIT - days[13].n),
    failed: unreachable(all.filter((l) => Date.parse(l.at) > now - 2 * DAY)),
    daily: days.filter((d) => d.day > first),
  };
}
