// 測試用的 RevenueCat 事件（欄位照 webhook 文件）。
export const U1 = "11111111-1111-4111-8111-111111111111";
export const U2 = "22222222-2222-4222-8222-222222222222";
export const DAY = 86_400_000;
export const NOW = Date.now();
let n = 0;

export function event(type: string, o: Record<string, unknown> = {}): Record<string, unknown> {
  n++;
  return {
    id: `evt-${n}`, type, event_timestamp_ms: NOW + n, app_user_id: U1, original_app_user_id: U1, aliases: [U1],
    product_id: "juango.pro_monthly", store: "APP_STORE", environment: "PRODUCTION",
    transaction_id: "t1", original_transaction_id: "t1",
    purchased_at_ms: NOW, expiration_at_ms: NOW + 30 * DAY, ...o,
  };
}
