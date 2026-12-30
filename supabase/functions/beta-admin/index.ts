// Supabase Edge Function 進入點。邏輯在 handler.ts（不依賴 Deno，可以用 node 測）。
// 官網後台用 anon key 呼叫，所以照一般方式部署（會檢查 JWT）；真正的權限是 x-admin-key。
import { serviceDb } from "../_shared/client.ts";
import { brevo } from "../_shared/brevo.ts";
import { handle } from "./handler.ts";

const db = serviceDb(Deno.env.get("ADM_AUDIT_KEY"));
const mail = brevo((k) => Deno.env.get(k));
Deno.serve((req) => handle(req, db, (k) => Deno.env.get(k), mail));
