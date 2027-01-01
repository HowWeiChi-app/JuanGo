// 賽季主題（35_賽季主題.sql）：選主題、出題、結算徽章。SQL 用 PGlite 跑，設定方法見 store-sql.test.ts。
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

const path = process.env.PGLITE, skip = path ? false : "沒設 PGLITE";
const M = "00000000-0000-0000-0000-000000000001";

test("賽季主題：日期選主題、關著不算、重跑不蓋掉開關、出題和徽章", { skip }, async () => {
  const { PGlite } = await import(pathToFileURL(path!).href);
  const pg = new PGlite();
  const read = (f: string) => readFileSync(new URL(`../../${f}`, import.meta.url), "utf8").replace(/\r/g, "");
  await pg.exec(`
    create role anon; create role authenticated; create role service_role;
    create table clock (t timestamp); insert into clock values ('2027-01-10 12:00');
    create function battle_local(t timestamptz default null) returns timestamp language sql stable as
      $$ select coalesce(t at time zone 'Asia/Taipei', (select c.t from clock c)) $$;
    create table juango_battle_words (term text primary key, lv smallint, pos text default '', zh text, meanings text[]);
    create table juango_battle_rounds (match_id uuid, n smallint, term text, zh text, to_zh boolean, prompt text, options text[], answer smallint);
    create function battle_clash(a text[], b text[], c text, d text) returns boolean language sql as $$ select false $$;
    create table juango_battle_ratings (user_id uuid, season text, rating int, start_rating int, peak_rating int, rookie_done boolean, games int default 0, primary key (user_id, season));
    create table juango_battle_badges (user_id uuid, season text, tier int, name text, primary key (user_id, season));
    create function battle_tier_info(r int) returns jsonb language sql as $$ select '{"index":2,"name":"二"}'::jsonb $$;
    create function battle_tier(r int) returns int language sql as $$ select 2 $$;
    create function battle_rules() returns jsonb language sql as $$ select '{"start_rating":[900,1000]}'::jsonb $$;
    insert into juango_battle_words select 'w' || l || '_' || i, l, 'n.', '字' || l || '_' || i, array['x'] from generate_series(1, 6) l, generate_series(1, 20) i;`);
  const s07 = read("07_排位賽.sql");
  for (const f of ["battle_season", "battle_season_first", "battle_season_last"]) {
    // 正式庫的預設參數是現在時間；測試改成看 clock
    await pg.exec(s07.match(new RegExp(`create or replace function public\\.${f}\\([\\s\\S]*?\\n\\$\\$;`))![0].replace("clock_timestamp()", "null"));
  }
  const sql = read("35_賽季主題.sql");
  await pg.exec(sql);
  const one = async (q: string) => Object.values((await pg.query(q)).rows[0] as any)[0] as any;
  const theme = async (day: string) => { await pg.exec(`update clock set t = '${day} 12:00'`); return one("select battle_season_info()->>'theme_key'"); };

  assert.equal(await theme("2027-01-10"), null);                       // 預設都關著
  await pg.exec("update juango_battle_season_themes set enabled = true");
  await pg.exec(sql);                                                  // 重跑不會關回去
  assert.equal(await theme("2027-01-24"), "gsat_final");
  assert.equal(await theme("2027-01-25"), "spring_foundation");
  assert.equal(await theme("2027-05-16"), "cap_final");
  assert.equal(await theme("2027-05-17"), "cap_bridge");
  assert.equal(await theme("2027-07-01"), "gsat_summer");
  assert.equal(await one("select battle_season_info()->>'last_day'"), "2027-09-30");

  // 學測決戰：等級 1 往 4–6 靠，變成 2；標了 gsat 的字要抽得到，答案也要對
  await theme("2027-01-10");
  await pg.exec(`insert into juango_battle_word_tags (term, tag) values ('w2_1', 'gsat');
    update juango_battle_season_themes set exam_share = 1 where theme_key = 'gsat_final';
    select battle_make_round('${M}', 1, 1); select battle_make_round('${M}', 2, 1);`);
  const rounds = (await pg.query("select * from juango_battle_rounds order by n")).rows as any[];
  assert.equal(rounds[0].term, "w2_1");
  assert.match(rounds[1].term, /^w2_(?!1$)/);                          // 標籤字用完了就抽一般字，不重複
  for (const r of rounds) { assert.equal(r.options.length, 4); assert.equal(r.options[r.answer], r.to_zh ? r.zh : r.term); }

  await pg.exec(`insert into juango_battle_ratings values ('${M}', '2027-S1', 1100, 900, 1150, true, 3); select battle_season_reset('2027-S1');`);
  assert.equal(await one("select name from juango_battle_badges"), "新春基礎・二");
  assert.equal(await one("select rating from juango_battle_ratings where season = '2027-S2'"), 1000);
});
