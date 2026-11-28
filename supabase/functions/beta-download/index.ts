// Supabase Edge Function 進入點。邏輯在 handler.ts（不依賴 Deno，可以用 node 測）。
// 瀏覽器直接打開這個網址（不帶 JWT），部署時要加 --no-verify-jwt。
import { serviceDb } from "../_shared/client.ts";
import { handle } from "./handler.ts";

const db = serviceDb();
Deno.serve((req) => handle(req, db, (k) => Deno.env.get(k)));
