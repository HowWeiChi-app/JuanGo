// 推播公告（supabase/46_推播公告.sql）：取一則到期的 → 一批一批送 → 每批記下進度。
// 中途斷掉時，下一次從記下的地方接著送。不依賴 Deno，node 也能測。
import type { Db } from "../_shared/db.ts";
import { type Phone, type Result, type Senders, SetupError } from "./senders.ts";

const BATCH = 200, PARALLEL = 40;
/** Edge Function 有時間上限，到這裡就先收工，剩下的下一分鐘接著送 */
const BUDGET = 90_000;

type Taken = { id: number; title: string; body: string; url: string | null; audience: string; after_id: number };

export async function run(db: Db, send: Senders, now = Date.now): Promise<Response> {
  if (!send.ios && !send.android) return new Response("push not set", { status: 500 });
  const start = now();
  const call = async <T>(fn: string, args?: Record<string, unknown>): Promise<T> => {
    const { data, error } = await db.rpc(fn, args);
    if (error) throw new Error(`${fn}: ${error.message}`);
    return data as T;
  };
  let id = 0, audience = "", sent = 0, failed = 0;
  try {
    const n = (await call<Taken[] | null>("juango_announce_take"))?.[0];
    if (!n) return new Response("nothing due");
    ({ id, audience } = n);
    let after = Number(n.after_id);
    while (true) {
      const phones = (await call<Phone[] | null>("juango_announce_tokens", { p_id: id, p_audience: audience, p_after: after, p_limit: BATCH })) ?? [];
      if (!phones.length) break;
      const results: Result[] = [];
      for (let i = 0; i < phones.length; i += PARALLEL) {
        results.push(...await Promise.all(phones.slice(i, i + PARALLEL).map(async (p): Promise<Result> => {
          const go = send[p.platform];
          if (!go) return "failed";
          try {
            return await go(p, n);
          } catch (e) {
            if (e instanceof SetupError) throw e;
            console.error("push failed", e instanceof Error ? e.message : e);
            return "failed";
          }
        })));
      }
      after = Number(phones[phones.length - 1].id);
      const count = (r: Result) => results.filter((x) => x === r).length;
      sent += count("sent"); failed += count("failed");
      const pause = phones.length === BATCH && now() - start > BUDGET;
      await call("juango_announce_progress", {
        p_id: id, p_after: after, p_sent: count("sent"), p_failed: count("failed"),
        p_dead: phones.filter((_, i) => results[i] === "dead").map((p) => p.id), p_pause: pause,
      });
      if (phones.length < BATCH) break;
      if (pause) return new Response(`paused: sent ${sent}, failed ${failed}`, { status: 202 });
    }
    await call("juango_announce_done", { p_id: id, p_audience: audience });
    return new Response(`sent ${sent}, failed ${failed}`);
  } catch (e) {
    const message = e instanceof Error ? e.message : String(e);
    console.error("announce failed", message);
    if (id) await db.rpc("juango_announce_done", { p_id: id, p_audience: audience, p_error: message.slice(0, 300) });
    return new Response(message, { status: 500 });
  }
}
