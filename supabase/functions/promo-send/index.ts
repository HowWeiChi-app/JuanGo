// Supabase Edge Function 進入點。邏輯在 handler.ts（不依賴 Deno，可以用 node 測）。
import { serviceDb } from "../_shared/client.ts";
import { brevo } from "../_shared/brevo.ts";
import { handle } from "./handler.ts";

const db = serviceDb();
const mail = brevo((k) => Deno.env.get(k));
Deno.serve((req) => handle(req, db, (k) => Deno.env.get(k), mail));
