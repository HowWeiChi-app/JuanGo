// Supabase Edge Function 進入點。邏輯在 handler.ts（不依賴 Deno，可以用 node 測）。
// 官網直接呼叫，部署時要加 --no-verify-jwt。
// 通知信用 EdgeRuntime.waitUntil 在回應之後寄，使用者不用等寄信。
import { serviceDb } from "../_shared/client.ts";
import { brevo, CONTACT_FROM } from "../_shared/brevo.ts";
import { handle } from "./handler.ts";

declare const EdgeRuntime: { waitUntil: (p: Promise<unknown>) => void } | undefined;

const db = serviceDb();
const mail = brevo((k) => Deno.env.get(k), fetch, "HowWeiChi 聯絡我們", Deno.env.get("CONTACT_FROM") || CONTACT_FROM);
const later = (p: Promise<unknown>) => {
  if (typeof EdgeRuntime !== "undefined") EdgeRuntime.waitUntil(p);
  else p.catch(() => {});
};
Deno.serve((req) => handle(req, db, (k) => Deno.env.get(k), fetch, mail, later));
