// Supabase Edge Function 進入點。邏輯在 handler.ts（不依賴 Deno，可以用 node 測）。
// pg_cron 每 12 小時呼叫一次，部署時要加 --no-verify-jwt：誰叫都只會檢查還沒看過的名稱，10 分鐘內重叫不會再做，回應不含名稱。
// 需要的 secrets：ANTHROPIC_API_KEY（和 functions/ai 同一個）、BREVO_API_KEY、ALERT_EMAIL（沒設就寄到 GMAIL_USER）。
import { brevo } from "../_shared/brevo.ts";
import { serviceDb } from "../_shared/client.ts";
import { run } from "./handler.ts";

const env = (k: string) => Deno.env.get(k);
const db = serviceDb();
const mail = brevo(env, fetch, "捲字 JuanGo 監控");
Deno.serve(() => run(db, env, mail));
