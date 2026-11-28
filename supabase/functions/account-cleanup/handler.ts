// 把刪掉的帳號留在 Storage 的檔案清掉（清單由 25_刪帳號清資料.sql 的 storage_trash_take 提供）。
import type { Db } from "../_shared/db.ts";

export type Trash = { bucket: string; path: string };

export async function run(db: Db): Promise<Response> {
  if (!db.removeFrom) return new Response("storage not configured", { status: 500 });
  const taken = await db.rpc("storage_trash_take", {});
  if (taken.error) return new Response(taken.error.message, { status: 500 });
  const buckets = new Map<string, string[]>();
  for (const t of (taken.data ?? []) as Trash[]) {
    buckets.set(t.bucket, [...(buckets.get(t.bucket) ?? []), t.path]);
  }
  let removed = 0, failed = 0;
  for (const [bucket, paths] of buckets) {
    for (let i = 0; i < paths.length; i += 100) {
      const part = paths.slice(i, i + 100);
      try {
        // 刪成功才從清單拿掉；失敗的留著下一個小時再試
        await db.removeFrom(bucket, part);
        const done = await db.rpc("storage_trash_done", { p_bucket: bucket, p_paths: part });
        if (done.error) throw new Error(done.error.message);
        removed += part.length;
      } catch (e) {
        console.error(`${bucket}: ${e instanceof Error ? e.message : e}`);
        failed += part.length;
      }
    }
  }
  return failed
    ? new Response(`removed ${removed}, failed ${failed}`, { status: 502 })
    : new Response(`removed ${removed}`);
}
