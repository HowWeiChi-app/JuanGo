// 免費版超過 1000 個單字的提醒信（supabase/24_單字上限提醒.sql）。
// 取出該寄的 → 寄出 → 成功才記下來；寄失敗的一小時後會再取到。不依賴 Deno，node 也能測。
import type { Db } from "../_shared/db.ts";
import type { Mail } from "../_shared/mail-type.ts";

export const LIMIT = 1000;
export const GRACE_DAYS = 30;
const DAY = 86_400_000;
const CONTACT = "https://howweichi.me/contact/";
const TERMS = "https://howweichi.me/terms/#limit";

export type Due = { user_id: string; email: string; words: number; over_since: string; stage: number };

/** 改為唯讀的日期，台灣時間「12 月 28 日」 */
export function freezeDate(overSince: string): string {
  const d = new Date(Date.parse(overSince) + GRACE_DAYS * DAY);
  const p = new Intl.DateTimeFormat("en-US", { timeZone: "Asia/Taipei", month: "numeric", day: "numeric" }).formatToParts(d);
  const get = (t: string) => p.find((x) => x.type === t)!.value;
  return `${get("month")} 月 ${get("day")} 日`;
}

/** 距離改為唯讀還有幾天（不足一天算一天） */
export const daysLeft = (overSince: string, now: number): number =>
  Math.max(1, Math.ceil((Date.parse(overSince) + GRACE_DAYS * DAY - now) / DAY));

export function warnEmail(r: Due, now: number): { subject: string; text: string; html: string } {
  const date = freezeDate(r.over_since), left = daysLeft(r.over_since, now);
  const subject = r.stage >= 3
    ? `捲字：${date}起改為唯讀（單字超過上限）`
    : `捲字：單字超過上限，還有 ${left} 天`;
  const lines = [
    `你的「我的單字」超過免費版上限了：上次打開 App 時有 ${r.words} 個，上限是 ${LIMIT} 個（大考詞彙和考古題加入的字不算）。`,
    `${date}起如果還超過 ${LIMIT} 個，會改為唯讀模式：不能再新增單字，直到不超過上限。存好的字不會被刪除，一樣能瀏覽和複習。`,
    `在那之前訂閱 Pro，或自己刪到 ${LIMIT} 個以下，就不會凍結。已經處理好的話，打開 App 一次就會更新。`,
  ];
  const note = "這封信由系統自動寄出，請不要直接回覆。";
  const text = [...lines, `說明：${TERMS}`, `${note}有問題請到 ${CONTACT}`].join("\n\n");
  const html = `<div style="font:15px/1.7 -apple-system,sans-serif;color:#1d1d1f;max-width:520px">${
    lines.map((l) => `<p>${l}</p>`).join("")
  }<p><a href="${TERMS}">單字上限的說明</a></p><p style="color:#6e6e73;font-size:13px">${note}有問題請到<a href="${CONTACT}">聯絡我們</a>。</p></div>`;
  return { subject, text, html };
}

export async function run(db: Db, mail: Mail | null, now = Date.now()): Promise<Response> {
  // 先確認寄得出去再取資料，免得白白佔住一小時
  if (!mail) return new Response("mail not set", { status: 500 });
  const { data, error } = await db.rpc("quota_mail_take");
  if (error) return new Response(error.message, { status: 500 });
  const due = (data ?? []) as Due[];
  let sent = 0, failed = 0;
  for (const r of due) {
    try {
      await mail({ to: r.email, ...warnEmail(r, now) });
    } catch (e) {
      failed++;
      console.error("quota mail failed", e instanceof Error ? e.message : e);
      continue;
    }
    sent++;
    const done = await db.rpc("quota_mail_done", { p_user: r.user_id, p_stage: r.stage });
    if (done.error) console.error("quota_mail_done failed", done.error.message);
  }
  return new Response(`sent ${sent}${failed ? `, failed ${failed}` : ""}`, { status: failed ? 502 : 200 });
}
