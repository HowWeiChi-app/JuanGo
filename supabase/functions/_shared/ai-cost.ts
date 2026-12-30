// Claude API 的花費：算錢、記進儲值餘額的帳（supabase/69_AI餘額.sql）。每個叫 Claude 的 function 拿到回應就要記一次。
// 記帳失敗只寫 log，不影響原本的事。不依賴 Deno，node 也能測。
import type { Db } from "./db.ts";

// 每百萬 token 幾美元＝每個 token 幾微美元：[模型開頭, 輸入, 輸出]。認不得的按最貴的算
const PRICES: [string, number, number][] = [["claude-haiku-5-5", 0.1, 0.5], ["claude-haiku-4-5", 1, 5], ["claude-sonnet-5", 2, 10]];

type Usage = { input_tokens?: number; output_tokens?: number; cache_creation_input_tokens?: number; cache_read_input_tokens?: number; model?: string; type?: string };

/** 這次回應花了多少微美元。有換手（fallbacks）時每一次嘗試都算，各照自己模型的價錢 */
export function costMicros(data: { model?: string; usage?: Usage & { iterations?: Usage[] } }, requested: string): number {
  const tries = data.usage?.iterations?.length ? data.usage.iterations : [data.usage ?? {}];
  const total = tries.reduce((sum, u) => {
    const model = u.model ?? (u.type === "message" ? requested : data.model ?? requested);
    const [, input, output] = PRICES.find(([m]) => model.startsWith(m)) ?? ["", 10, 50];
    const read = (u.input_tokens ?? 0) + (u.cache_creation_input_tokens ?? 0) + (u.cache_read_input_tokens ?? 0);
    return sum + read * input + (u.output_tokens ?? 0) * output;
  }, 0);
  return Math.max(1, Math.ceil(total));
}

/** 記一次花費，回花了多少。要在檢查 stop_reason 之前叫：拒答、太長一樣收費 */
export async function aiSpent(db: Db, source: "words" | "analysis" | "review" | "names", data: Parameters<typeof costMicros>[0], requested: string): Promise<number> {
  const micros = costMicros(data, requested);
  await quiet(db, "ai_spent", { p_source: source, p_micros: micros });
  return micros;
}

/** 請求失敗時叫。是餘額不足就記下來，回 true */
export async function aiFailed(db: Db, message: unknown): Promise<boolean> {
  if (!/credit balance is too low/i.test(String(message ?? ""))) return false;
  await quiet(db, "ai_credit_out", {});
  return true;
}

async function quiet(db: Db, fn: string, args: Record<string, unknown>) {
  try {
    const { error } = await db.rpc(fn, args);
    if (error) console.error(fn, error.message);
  } catch (e) { console.error(fn, e instanceof Error ? e.message : e); }
}
