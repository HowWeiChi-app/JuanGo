// Supabase Edge Function 進入點。邏輯在 handler.ts（不依賴 Deno，可以用 node 測）。
// RevenueCat 呼叫時沒有 Supabase 的 JWT，部署要加 --no-verify-jwt；權限是 Authorization 的密鑰。
import { serviceDb } from "../_shared/client.ts";
import { handle } from "./handler.ts";

const db = serviceDb();
Deno.serve((req) => handle(req, db, (k) => Deno.env.get(k)));
