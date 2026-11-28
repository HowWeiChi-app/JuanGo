// Supabase Edge Function 進入點。邏輯在 handler.ts（不依賴 Deno，可以用 node 測）。
// pg_cron 每小時呼叫一次，部署時要加 --no-verify-jwt：誰叫都只會寄出已經到期的提醒信，寄過的不會再寄。
import { serviceDb } from "../_shared/client.ts";
import { brevo } from "../_shared/brevo.ts";
import { run } from "./handler.ts";

const db = serviceDb();
const mail = brevo((k) => Deno.env.get(k), fetch, "捲字 JuanGo");
Deno.serve(() => run(db, mail));
