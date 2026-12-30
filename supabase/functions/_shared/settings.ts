// 後台「系統設定」的值（68_後台設定.sql）。讀不到就丟錯誤：開關不明時不要自動處理。
import type { Db } from "./db.ts";

export async function settings(db: Db): Promise<(key: string) => number> {
  const { data, error } = await db.rpc("adm_settings");
  if (error || !data) throw new Error(`adm_settings: ${error?.message ?? "empty"}`);
  return (key) => {
    const v = (data as Record<string, { value: number } | undefined>)[key]?.value;
    if (typeof v !== "number") throw new Error(`adm_settings: ${key}`);
    return v;
  };
}
