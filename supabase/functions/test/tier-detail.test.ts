// 段位詳細（08_對戰社交.sql 的 battle_tier_detail）：沒有真人打過的段位不給勝率。SQL 用 PGlite 跑，設定方法見 store-sql.test.ts。
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

const path = process.env.PGLITE, skip = path ? false : "沒設 PGLITE";
const [A, B] = [1, 2].map((n) => `00000000-0000-0000-0000-00000000000${n}`);

test("段位勝率：沒人、只有電腦的段位是 null；真人不多標成估計值", { skip }, async () => {
  const { PGlite } = await import(pathToFileURL(path!).href);
  const pg = new PGlite();
  const sql = readFileSync(new URL("../../08_對戰社交.sql", import.meta.url), "utf8");
  const fn = sql.match(/create or replace function public\.battle_tier_detail\(\)[\s\S]*?\nend \$\$;/)![0];
  await pg.exec(`
    create schema auth;
    create function auth.uid() returns uuid language sql as $$ select '${A}'::uuid $$;
    create table juango_battle_ratings (user_id uuid, season text, rating int, games int, wins int, losses int, draws int);
    create function battle_season() returns text language sql as $$ select '2027-S1' $$;
    create function battle_season_label(s text) returns text language sql as $$ select s $$;
    create function battle_season_last(s text) returns date language sql as $$ select date '2027-03-31' $$;
    create function battle_bot_seed(s text) returns void language sql as $$ select $$;
    create function battle_rules() returns jsonb language sql as $$ select '{"start_rating":[900,1000,1100,1200],"tiers":[
      {"name":"一","from":0,"win":28,"loss":14},{"name":"二","from":1100,"win":25,"loss":17},
      {"name":"三","from":1200,"win":20,"loss":20},{"name":"四","from":1400,"win":18,"loss":22}]}'::jsonb $$;
    insert into juango_battle_ratings values ('${A}', '2027-S1', 1000, 4, 3, 1, 0), ('${B}', '2027-S1', 1250, 60, 40, 20, 0);
    -- 真人兩個，加上第二段位的一個電腦；第四段位沒人
    create function battle_season_pool(p text) returns table (user_id uuid, rating int, games int) language sql as $$
      select user_id, rating, games from juango_battle_ratings union all select null, 1150, 30 $$;
    ${fn}`);
  const d = (await pg.query("select battle_tier_detail() as x")).rows[0].x;
  assert.deepEqual(d.tiers.map((t: any) => [t.players, t.win_rate, t.estimated]), [
    [1, 0.382, true],   // (3 + 0.333 × 30) ÷ (4 + 30)
    [1, null, false],   // 只有電腦
    [1, 0.611, false],  // (40 + 0.5 × 30) ÷ (60 + 30)
    [0, null, false],   // 沒人
  ]);
});
