// Supabase Edge Function 進入點。邏輯在 handler.ts（不依賴 Deno，可以用 node 測）。
// pg_cron 每 10 分鐘呼叫一次，部署時要加 --no-verify-jwt：誰叫都只會處理排隊中的申請，名額、次數和重複都由資料庫擋，回應只有件數。
// 需要的 secrets：ANTHROPIC_API_KEY、BREVO_API_KEY、REVENUECAT_SECRET_KEY、ALERT_EMAIL（沒設就寄到 GMAIL_USER）。
import { brevo } from "../_shared/brevo.ts";
import { serviceDb } from "../_shared/client.ts";
import { run } from "./handler.ts";

const env = (k: string) => Deno.env.get(k);
const db = serviceDb();
Deno.serve(() => run(db, env, { user: brevo(env), dev: brevo(env, fetch, "捲字 JuanGo 監控") }));
