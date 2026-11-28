// 用 node 測刪帳號後的檔案清理：node --test supabase/functions/test/
// 資料庫和 Storage 換成假的。SQL 本身（25_刪帳號清資料.sql）要在 Supabase 上測。
import { test } from "node:test";
import assert from "node:assert/strict";
import { run, type Trash } from "../account-cleanup/handler.ts";
import type { Db } from "../_shared/db.ts";

function setup(rows: Trash[], broken = "") {
  const removed: [string, number][] = [], done: [string, number][] = [];
  const db = {
    async rpc(fn: string, a: { p_bucket: string; p_paths: string[] }) {
      if (fn === "storage_trash_take") return { data: rows, error: null };
      if (fn === "storage_trash_done") { done.push([a.p_bucket, a.p_paths.length]); return { data: null, error: null }; }
      throw new Error("unknown rpc " + fn);
    },
    async removeFrom(bucket: string, paths: string[]) {
      if (bucket === broken) throw new Error("boom");
      removed.push([bucket, paths.length]);
    },
  } as unknown as Db;
  return { db, removed, done };
}

const files = (bucket: string, n: number) => Array.from({ length: n }, (_, i) => ({ bucket, path: `u/${i}.jpg` }));

test("照 bucket 分批刪，刪成功才從清單拿掉", async () => {
  const { db, removed, done } = setup([...files("textbook-pages", 150), ...files("promo-proofs", 1)]);
  const res = await run(db);
  assert.equal(res.status, 200);
  assert.equal(await res.text(), "removed 151");
  const batches: [string, number][] = [["textbook-pages", 100], ["textbook-pages", 50], ["promo-proofs", 1]];
  assert.deepEqual(removed, batches);
  assert.deepEqual(done, batches);
});

test("刪失敗的留在清單，不影響別的 bucket", async () => {
  const { db, done } = setup([...files("textbook-pages", 2), ...files("promo-proofs", 1)], "textbook-pages");
  const res = await run(db);
  assert.equal(res.status, 502);
  assert.equal(await res.text(), "removed 1, failed 2");
  assert.deepEqual(done, [["promo-proofs", 1]]);
});

test("沒有要刪的；SQL 還沒跑時回錯誤", async () => {
  assert.equal(await (await run(setup([]).db)).text(), "removed 0");
  const db = { rpc: async () => ({ data: null, error: { message: "no function" } }), removeFrom: async () => {} } as unknown as Db;
  assert.equal((await run(db)).status, 500);
});
