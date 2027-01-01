// 活動個資自動刪除（75_活動清資料.sql）：用 PGlite 跑真的 SQL，跑法見 store-sql.test.ts。沒設 PGLITE 就略過
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

const path = process.env.PGLITE, skip = path ? false : "沒設 PGLITE";
const sql = (f: string) => readFileSync(new URL(`../../${f}`, import.meta.url), "utf8");

test("結束超過 90 天才刪申請和截圖；沒送出的截圖、舊的 IP 雜湊也清；別的活動不動", { skip }, async () => {
  const { PGlite } = await import(pathToFileURL(path!).href);
  const pg = new PGlite();
  const col = async (q: string) => (await pg.query(q)).rows.map((r: any) => Object.values(r)[0]);
  await pg.exec(`create role anon; create role authenticated; create role service_role; create schema storage; create schema cron;
    create table storage.buckets (id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);
    create table storage.objects (bucket_id text, name text, created_at timestamptz);
    create table cron.job (jobname text primary key, schedule text, command text);
    create function cron.schedule(n text, s text, c text) returns int language sql as $$ insert into cron.job values (n, s, c) returning 1 $$;
    create function cron.unschedule(n text) returns boolean language sql as $$ delete from cron.job where jobname = n returning true $$;
    create table public.storage_trash (bucket text, path text, queued_at timestamptz default now(), primary key (bucket, path));`);
  await pg.exec(sql("17_社群活動.sql"));
  await pg.exec(sql("75_活動清資料.sql"));
  await pg.exec(sql("75_活動清資料.sql")); // 可重跑
  assert.deepEqual((await pg.query("select * from cron.job")).rows, [{ jobname: "promo-cleanup", schedule: "41 19 * * *", command: "select public.promo_cleanup_daily()" }]);

  await pg.exec(`
    insert into promo_campaigns (id, quota, ends_at) values ('old', 9, now() - interval '89 days'), ('now', 9, now() + interval '1 day'), ('forever', 9, null);
    insert into promo_claims (campaign, email, post_url, post_platform, likes, views, app, device, proof_image_path) values
      ('old', 'a@x.com', 'u1', 'threads', 100, 0, 'juango', 'ios', 'p/old.png'), ('old', 'b@x.com', 'u2', 'threads', 100, 0, 'juango', 'ios', null),
      ('now', 'a@x.com', 'u1', 'threads', 100, 0, 'juango', 'ios', 'p/now.png'), ('forever', 'a@x.com', 'u1', 'threads', 100, 0, 'juango', 'ios', null);
    insert into storage.objects values ('promo-proofs', 'p/old.png', now() - interval '99 days'), ('promo-proofs', 'p/now.png', now() - interval '9 days'),
      ('promo-proofs', 'p/orphan.png', now() - interval '2 days'), ('promo-proofs', 'p/uploading.png', now()), ('textbook-pages', 'x.jpg', now() - interval '9 days');
    insert into promo_hits (ip_hash, kind, at) values ('h1', 'submit', now() - interval '2 days'), ('h2', 'submit', now());`);

  await pg.exec("select promo_cleanup_daily()");
  assert.equal((await col("select count(*)::int from promo_claims"))[0], 4, "89 天還不刪");
  assert.deepEqual(await col("select path from storage_trash order by path"), ["p/orphan.png"], "剛上傳的、有申請的、別的 bucket 不動");
  assert.deepEqual(await col("select ip_hash from promo_hits"), ["h2"]);

  await pg.exec("update promo_campaigns set ends_at = now() - interval '91 days' where id = 'old'");
  await pg.exec("select promo_cleanup_daily(); select promo_cleanup_daily();");
  assert.deepEqual(await col("select campaign from promo_claims order by 1"), ["forever", "now"]);
  assert.deepEqual(await col("select path from storage_trash order by path"), ["p/old.png", "p/orphan.png"]);
  await assert.rejects(pg.exec("set role authenticated; select promo_cleanup_daily()"), /permission denied/);
});
