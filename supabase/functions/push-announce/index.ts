// Supabase Edge Function 進入點。邏輯在 handler.ts（不依賴 Deno，可以用 node 測）。
// pg_cron 有公告要送時才呼叫，部署時要加 --no-verify-jwt：誰叫都只會送出資料表裡已經到期的公告，送過的不會再送。
// 需要的 secrets：APNS_KEY（.p8 的內容）、APNS_KEY_ID、APNS_TEAM_ID、FCM_SERVICE_ACCOUNT（Firebase 服務帳戶的 JSON）。
// 只設定其中一邊也可以，另一邊的手機會記成失敗。
import { serviceDb } from "../_shared/client.ts";
import { run } from "./handler.ts";
import { senders } from "./senders.ts";

const db = serviceDb();
const send = senders((k) => Deno.env.get(k), fetch);
Deno.serve(() => run(db, send));
