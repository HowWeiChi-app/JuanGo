// 通知開發者自己：推播到捲字 Adm（supabase/65_後台推播.sql），一支都沒送到才寄信。
// 推播會出現在鎖定畫面，內容不放使用者的 Email、名稱或訊息，細節打開後台看。不依賴 Deno，node 也能測。
import type { Db } from "./db.ts";
import type { Env } from "./http.ts";
import type { Mail } from "./mail-type.ts";
import { senders } from "../push-announce/senders.ts";

/** 點通知打開哪一頁：申請、審核、回報、總覽 */
export type Page = "apply" | "review" | "reports" | "overview";
export type Push = { title: string; body: string; open: Page };
export type Letter = { subject: string; text: string; html: string; replyTo?: string };
type Phone = { token: string; device: string; sandbox: boolean };
export type Post = { db: Db; env: Env; http: typeof fetch; mail: Mail | null; to?: string; wait?: number };

export const ADMIN_APP = "me.howweichi.hwcadmin";

/** 送到幾支。任何一步出錯都當沒送到，讓信補上 */
async function pushed(p: Post, n: Push): Promise<number> {
  // Apple 一直沒回應就放棄，不能拖到信也寄不出去
  const http = ((url: string, init?: RequestInit) => p.http(url, { ...init, signal: AbortSignal.timeout(p.wait ?? 4000) })) as typeof fetch;
  const send = senders(p.env, http).ios;
  const bound = new Set((p.env("ADMIN_DEVICE_KEYS") ?? "").split(",").map((k) => k.trim().split(":")[0]).filter(Boolean));
  if (!send || !bound.size) return 0;
  let sent = 0;
  try {
    const { data, error } = await p.db.rpc("admin_phones");
    if (error) throw new Error(error.message);
    for (const x of (data ?? []) as Phone[]) {
      if (!bound.has(x.device)) continue;
      const r = await send({ id: 0, token: x.token, platform: "ios", bundle: ADMIN_APP, sandbox: x.sandbox }, { id: 0, title: n.title, body: n.body, url: null, open: n.open });
      if (r === "sent") sent++;
      if (r === "dead") await p.db.rpc("admin_phone_drop", { p_token: x.token });
    }
  } catch (e) { console.error("後台推播", e instanceof Error ? e.message : e); }
  return sent;
}

/** both：推播和信都要（聯絡表單可以直接回信、可疑異動不能漏看）。該寄的信寄不出去會丟錯誤 */
export async function tell(p: Post, n: Push, letter: Letter, both = false): Promise<void> {
  const write = p.mail && p.to ? () => p.mail!({ to: p.to!, ...letter }) : null;
  if (both && write) {
    await Promise.all([write(), pushed(p, n)]);   // 同時送，推播再慢也不影響信；pushed 不會丟錯誤
    return;
  }
  if (await pushed(p, n)) return;
  if (!write) throw new Error("推播和信都沒設定");
  await write();
}
