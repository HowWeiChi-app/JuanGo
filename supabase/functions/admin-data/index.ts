// Supabase Edge Function 進入點。邏輯在 handler.ts（不依賴 Deno，可以用 node 測）。
// 照 admin-monitor 一樣部署（會檢查 JWT）；真正的權限是 x-admin-key（後台密碼 BETA_ADMIN_KEY）。
import { serviceDb } from "../_shared/client.ts";
import { handle } from "./handler.ts";

const db = serviceDb(Deno.env.get("ADM_AUDIT_KEY"));
Deno.serve((req) => handle(req, db, (k) => Deno.env.get(k)));
