// Supabase Edge Function 進入點。邏輯在 handler.ts（不依賴 Deno，可以用 node 測）。
// 監控後台用 publishable/anon key 呼叫，所以照 beta-admin 一般方式部署
// （會檢查 JWT）；真正的權限是 x-admin-key（後台密碼 BETA_ADMIN_KEY）。
// 如果瀏覽器主控台看到 OPTIONS 回 401，是預檢被 JWT 檢查擋下來，
// 改用 supabase functions deploy admin-monitor --no-verify-jwt 重新部署，
// 跟 beta-admin 在 README 裡的說明一樣。
import { serviceDb } from "../_shared/client.ts";
import { handle } from "./handler.ts";

const db = serviceDb();
Deno.serve((req) => handle(req, db, (k) => Deno.env.get(k)));
