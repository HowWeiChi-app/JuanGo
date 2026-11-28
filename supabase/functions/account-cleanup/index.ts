// Supabase Edge Function 進入點。邏輯在 handler.ts（不依賴 Deno，可以用 node 測）。
// pg_cron 每小時呼叫一次，部署時要加 --no-verify-jwt：誰叫都只會刪掉本來就該刪的檔案。
import { serviceDb } from "../_shared/client.ts";
import { run } from "./handler.ts";

const db = serviceDb();
Deno.serve(() => run(db));
