// 好友上線與邀請（47）、群組（48）、課本投稿（49）、分享時間（01）、後台處理名稱和回報（55、56、57）。SQL 用 PGlite 跑，設定方法見 store-sql.test.ts。
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

const path = process.env.PGLITE, skip = path ? false : "沒設 PGLITE";
const [A, B, C] = [1, 2, 3].map((n) => `00000000-0000-0000-0000-00000000000${n}`);
const M = "10000000-0000-0000-0000-000000000001";
const file = (f: string) => readFileSync(new URL(`../../${f}`, import.meta.url), "utf8").replace(/^create extension.*$/gm, "");

async function setup() {
  const { PGlite } = await import(pathToFileURL(path!).href);
  const pg = new PGlite();
  await pg.exec(`
    create role anon; create role authenticated; create role service_role;
    create schema auth; create schema 管理; create table auth.users (id uuid primary key);
    create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
    create schema cron; create table cron.job (jobname text);
    create function cron.unschedule(n text) returns boolean language sql as $$ delete from cron.job where jobname = n; select true $$;
    create function cron.schedule(n text, s text, c text) returns bigint language sql as $$ insert into cron.job values (n); select 1::bigint $$;
    create table juango_battle_players (user_id uuid primary key references auth.users on delete cascade, name text, pid text, rating int);
    create table juango_battle_locked_names (name text primary key); create table juango_battle_bot_removed (name text primary key);
    create table juango_nickname_reports (id bigserial, reporter uuid, target uuid, nickname text, reason text, status text default 'pending', created_at timestamptz default now());
    create table juango_battle_blocks (blocker uuid, blocked uuid);
    create function battle_blocked_between(x uuid, y uuid) returns boolean language sql stable as $$ select exists (select 1 from juango_battle_blocks where (blocker, blocked) in ((x, y), (y, x))) $$;
    create function battle_player(l int) returns juango_battle_players language sql as $$ select p from juango_battle_players p where user_id = auth.uid() $$;
    create function battle_side(u uuid, n text, r int, s int, v uuid) returns jsonb language sql stable as $$ select jsonb_build_object('name', name, 'pid', pid, 'rating', rating) from juango_battle_players where user_id = u $$;
    create table juango_battle_matches (id uuid primary key, code text, status text, p1 uuid, p2 uuid, bot_rating int,
      p1_seen timestamptz default clock_timestamp(), p2_seen timestamptz default clock_timestamp(), created_at timestamptz default now());
    create table juango_battle_friends (user_id uuid, friend_id uuid, primary key (user_id, friend_id));
    create table juango_battle_invites (id bigint generated always as identity primary key, match_id uuid references juango_battle_matches on delete cascade,
      from_user uuid, to_user uuid, created_at timestamptz not null default now(), unique (match_id, to_user));
    insert into auth.users values ('${A}'), ('${B}'), ('${C}');
    insert into juango_battle_players values ('${A}', '甲', 'aaaaaaaaaa', 1200), ('${B}', '乙', 'bbbbbbbbbb', 1500), ('${C}', '丙', 'cccccccccc', 900);
    insert into juango_battle_friends values ('${A}', '${B}'), ('${B}', '${A}');`);
  for (const f of ["01_基礎資料表.sql", "47_好友上線與邀請.sql", "48_群組.sql", "49_課本投稿.sql"]) { await pg.exec(file(f)); await pg.exec(file(f)); }   // 可重跑
  const as = async (uid: string, q: string, args: unknown[] = []) => {
    await pg.query("select set_config('test.uid', $1, false)", [uid]);
    return Object.values((await pg.query(`select ${q} as x`, args)).rows[0] as Record<string, any>)[0];
  };
  return { pg, as };
}

test("邀請：離線不能邀請；看到、拒絕會同步回來；拒絕後可以再邀請", { skip }, async () => {
  const { pg, as } = await setup();
  await pg.query("insert into juango_battle_matches (id, code, status, p1) values ($1, 'ROOM', 'waiting', $2)", [M, A]);
  const invite = () => as(A, "battle_room_invite($1, 'BBBBBBBBBB')", [M]);
  const status = async () => (await as(A, "battle_room_invites($1)", [M]))[0]?.status;
  assert.equal((await as(A, "battle_friend_list()"))[0].status, "offline");
  await assert.rejects(invite(), /不在線上/);
  assert.deepEqual(await as(B, "battle_my_invites()"), []);   // 乙打開 App
  assert.equal((await as(A, "battle_friend_list()"))[0].status, "online");
  await invite();
  assert.equal(await status(), "sent");
  const [got] = await as(B, "battle_my_invites()");
  assert.deepEqual([got.name, got.code], ["甲", "ROOM"]);
  await as(B, "battle_invite_dismiss($1)", [got.id]);
  assert.equal(await status(), "seen");
  assert.deepEqual(await as(B, "battle_my_invites()"), []);   // 同一次只跳一次
  assert.deepEqual(await as(A, "battle_room_invited($1)", [M]), ["bbbbbbbbbb"]);
  await as(B, "battle_invite_answer($1, false)", [got.id]);
  assert.equal(await status(), "declined");
  assert.deepEqual(await as(A, "battle_room_invited($1)", [M]), []);
  await invite();
  assert.equal(await status(), "sent");
  assert.equal((await as(B, "battle_my_invites()")).length, 1);
  await as(C, "battle_invite_answer($1, true)", [got.id]);   // 不是自己的邀請改不動
  assert.equal(await status(), "sent");
  await as(B, "battle_invite_dismiss($1)", [got.id]);
  await invite();                                            // 5 秒內連點不會再跳
  assert.equal(await status(), "seen");
  await pg.query("update juango_battle_invites set created_at = now() - interval '6 seconds'");
  await invite();                                            // 沒回應可以再邀請
  assert.equal(await status(), "sent");
  await pg.query("update juango_online set seen_at = now() - interval '31 seconds' where user_id = $1", [B]);
  await assert.rejects(invite(), /不在線上/);
  await pg.query("insert into juango_battle_matches (id, status, p1, p2) values ('10000000-0000-0000-0000-000000000002', 'playing', $1, $2)", [C, B]);
  assert.equal((await as(A, "battle_friend_list()"))[0].status, "playing");
  await assert.rejects(invite(), /正在對戰/);
});

test("分享清單的有效時間：1 小時到 7 天，沒送就是 72 小時，更新時重新計算", { skip }, async () => {
  const { pg } = await setup();
  await pg.query("select set_config('test.uid', $1, false)", [A]);
  const left = async (q: string) => Math.round(((await pg.query(`${q} returning extract(epoch from expires_at - now()) / 3600 as h`)).rows[0] as any).h);
  const add = (h: string) => left(`insert into juango_shared_lists (name, data${h && ", hours"}) values ('x', '{}'${h && ", " + h})`);
  assert.deepEqual([await add(""), await add("1"), await add("168"), await add("0"), await add("9999")], [72, 1, 168, 1, 168]);
  assert.equal(await left("update juango_shared_lists set hours = 5 where hours = 72"), 5);
});

test("群組：成員一起編輯；外人讀不到也改不了；管理者離開會交接", { skip }, async () => {
  const { pg, as } = await setup();
  const g = await as(A, "group_create('  三年  五班 ')");
  const mine = async (u: string) => await as(u, "group_mine()");
  const code = (await mine(A))[0].code;
  assert.equal((await mine(A))[0].name, "三年 五班");
  assert.deepEqual(await mine(B), []);
  await assert.rejects(as(B, "group_join('XXXXXXXX')"), /找不到/);
  // 自己封鎖了管理者：說得出原因；被管理者封鎖：含糊的訊息
  await pg.query("insert into juango_battle_blocks values ($1, $2)", [B, A]);
  await assert.rejects(as(B, "group_join($1)", [code]), /您封鎖了/);
  await pg.query("delete from juango_battle_blocks");
  await pg.query("insert into juango_battle_blocks values ($1, $2)", [A, B]);
  await assert.rejects(as(B, "group_join($1)", [code]), /無法加入/);
  await pg.query("delete from juango_battle_blocks");
  assert.equal(await as(B, "group_join($1)", [`${code.slice(0, 4)}-${code.slice(4)}`.toLowerCase()]), g);
  assert.equal(await as(B, "group_join($1)", [code]), g);   // 重複加入沒關係
  assert.deepEqual((await mine(B))[0].members.map((m: any) => [m.name, m.rating, m.owner, m.me]), [["甲", 1200, true, false], ["乙", 1500, false, true]]);

  const words = [{ w: "Harbor ", pos: "n.", zh: ["港口", " "] }, { w: "harbor", zh: ["重複"] }, { w: "123" }, { w: "run out", zh: "壞掉" }];
  const l = await as(A, "group_list_add($1, '第一課', $2)", [g, JSON.stringify(words)]);
  await assert.rejects(as(B, "group_list_add($1, '第一課')", [g]), /同名/);
  assert.deepEqual((await as(B, "group_list_words($1)", [l])).map((w: any) => [w.w, w.zh]).sort(), [["harbor", ["港口"]], ["run out", []]]);
  assert.equal(await as(B, "group_words_add($1, $2)", [l, JSON.stringify([{ w: "dawn", zh: ["黎明"] }, { w: "harbor", zh: ["別的"] }])]), 1);
  await as(A, "group_words_remove($1, array['run out'])", [l]);
  assert.equal((await mine(A))[0].lists[0].count, 2);

  for (const q of [`group_list_words(${l})`, `group_words_add(${l}, '[]')`, `group_words_remove(${l}, array['dawn'])`, `group_list_remove(${l})`, `group_list_add('${g}', 'x')`])
    await assert.rejects(as(C, q), /不在這個群組/, q);
  await assert.rejects(as(B, "group_kick($1, 'aaaaaaaaaa')", [g]), /管理者/);
  await as(C, "group_join($1)", [code]);
  await as(A, "group_kick($1, 'CCCCCCCCCC')", [g]);
  assert.deepEqual(await mine(C), []);
  await assert.rejects(as(C, "group_join($1)", [code]), /找不到/);   // 代碼換掉了

  await pg.query("delete from auth.users where id = $1", [A]);   // 刪帳號
  assert.deepEqual((await mine(B))[0].members.map((m: any) => [m.name, m.owner]), [["乙", true]]);
  await as(B, "group_leave($1)", [g]);
  assert.equal((await pg.query("select 1 from juango_groups")).rows.length, 0);
  assert.equal((await pg.query("select 1 from juango_group_words")).rows.length, 0);
});

test("課本投稿：待審的別人看不到；核准後公開；退回會寫原因", { skip }, async () => {
  const { pg, as } = await setup();
  const words = ["harbor", "dawn", "breeze", "remote", "island"].map((w) => ({ w, pos: "n.", zh: ["中文"], ex: "不收的例句" }));
  const send = (w: unknown[], lesson = "第 3 課") => as(A, "book_submit('龍騰', '高中英文第一冊', $1, $2)", [lesson, JSON.stringify(w)]);
  await assert.rejects(send(words.slice(1)), /至少/);
  await assert.rejects(send([...words.slice(1), { w: "nozh", zh: [] }]), /至少/);
  await assert.rejects(send(words, " "), /課次/);
  await assert.rejects(as("", "book_submit('', 'a', 'b', '[]')"), /登入/);
  const id = await send(words);
  assert.deepEqual(Object.keys((await as(A, "book_words($1)", [id]))[0]).sort(), ["pos", "w", "zh"]);
  assert.equal(await as(B, "book_words($1)", [id]), null);
  assert.deepEqual(await as(B, "book_search('')"), []);
  assert.equal((await as(A, "book_submissions_mine()"))[0].status, "pending");
  assert.equal((await pg.query(`select "狀態", "單字" from 管理.課本投稿`)).rows[0]["狀態"], "待審");
  await pg.query("select 管理.核准投稿($1)", [id]);
  const [hit] = await as(B, "book_search('龍騰')");
  assert.deepEqual([hit.book, hit.lesson, hit.word_count], ["高中英文 1", "L3", 5]   /* 舊版 App 打的字，對到列表的名稱 */);
  assert.deepEqual(await as(B, "book_search('%')"), []);
  assert.equal((await as("", "book_words($1)", [id])).length, 5);
  await as(A, "book_submission_remove($1)", [id]);   // 公開後不能自己收回
  assert.equal((await as(B, "book_search('')")).length, 1);
  await pg.query("select 管理.退回投稿($1, '單字不完整')", [id]);
  assert.deepEqual([(await as(A, "book_submissions_mine()"))[0].note, await as(B, "book_search('')")], ["單字不完整", []]);
  await as(A, "book_submission_remove($1)", [id]);
  assert.deepEqual(await as(A, "book_submissions_mine()"), []);
});

test("後台擋下名稱：群組、清單、投稿都處理，不能改回來；放行後可以再用；自動掃描不動群組", { skip }, async () => {
  const { pg, as } = await setup();
  const cut = (f: string, from: string, to: string) => { const s = file(f), i = s.indexOf(from); assert.ok(i >= 0, from); return s.slice(i, s.indexOf(to, i) + to.length); };
  await pg.exec("create or replace function battle_new_name() returns text language sql as $$ select '玩家000001' $$; alter table juango_battle_players add column name_locked boolean default false");
  await pg.exec(file("55_名稱掃描.sql"));
  await pg.exec(cut("56_申請自動化.sql", "create or replace function public.admin_name_decide", "$$;"));
  const rows = async (q: string) => (await pg.query(q)).rows as any[];
  const decide = async (t: string, bad: boolean) => (await pg.query("select admin_name_decide($1, $2) x", [t, bad])).rows[0] as any;

  const g = await as(A, "group_create('壞名字')"), h = await as(B, "group_create('壞名字')");
  await pg.exec(`insert into juango_nickname_reports (reporter, target, nickname) values ('${A}', '${B}', '乙'), ('${A}', '${C}', '丙'), ('${B}', '${C}', '丙');
    update juango_battle_players set name_locked = true where user_id in ('${B}', '${C}')`);
  for (const n of ["壞名字", "壞清單", "好清單"]) await as(A, "group_list_add($1, $2)", [g, n]);
  await pg.query("select set_config('test.uid', $1, false)", [A]);
  await pg.exec("insert into juango_shared_lists (name, data) values ('壞名字', '{}'); insert into juango_book_submissions (user_id, publisher, book, lesson, words, word_count) values ('" + A + "', '龍騰', '壞名字', 'L1', '[]', 0)");

  // AI 判斷不雅只記下來，群組要人工才會動
  await pg.exec(`select name_scan_save('[{"text":"壞名字","verdict":"bad","reason":"怪"}]')`);
  assert.equal((await rows("select count(*)::int n from juango_groups where name = '壞名字'"))[0].n, 2);

  assert.equal((await decide("壞名字", true)).x, "已換掉 2 個群組、2 個清單、退回 1 份投稿");
  await decide("壞清單", true);   // 同一個群組換兩個清單不會撞名
  assert.ok((await rows("select name from juango_groups")).every((r) => /^群組\d{6}$/.test(r.name)));
  assert.deepEqual((await rows("select regexp_replace(name, '\\d{6}', '#') n from juango_group_lists order by id")).map((r) => r.n), ["清單#", "清單#", "好清單"]);
  assert.match((await rows("select name from juango_shared_lists"))[0].name, /^清單\d{6}$/);
  assert.deepEqual((await rows("select status, note from juango_book_submissions"))[0], { status: "rejected", note: "名稱不適合公開，請修改後再投稿。" });
  assert.deepEqual((await rows("select verdict, renamed from juango_name_checks where text = '壞名字'"))[0], { verdict: "bad", renamed: 5 });

  await assert.rejects(as(A, "group_rename($1, ' 壞名字 ')", [g]), /不能使用/);
  await assert.rejects(as(A, "group_create('壞名字')"), /不能使用/);
  await assert.rejects(as(A, "group_list_add($1, '壞清單')", [g]), /不能使用/);
  await assert.rejects(pg.exec("update juango_shared_lists set name = '壞名字'"), /不能使用/);
  await decide("壞名字", false);
  await as(B, "group_rename($1, '壞名字')", [h]);
  // 檢舉跟著結案，被鎖住改名的解開；別的名稱不受影響
  const closed = async () => (await rows("select r.nickname n, r.status s, p.name_locked l from juango_nickname_reports r join juango_battle_players p on p.user_id = r.target order by r.id")).map((r) => [r.n, r.s, r.l]);
  await decide("乙", false);
  assert.deepEqual(await closed(), [["乙", "dismissed", false], ["丙", "pending", true], ["丙", "pending", true]]);
  assert.equal((await decide("丙", true)).x, "已換掉 1 位玩家");
  assert.deepEqual((await closed()).slice(1), [["丙", "confirmed", false], ["丙", "confirmed", false]]);
  assert.equal((await decide("沒人用", true)).x, "已經沒有人使用，之後也不能再用");
  for (const role of ["anon", "authenticated"]) assert.equal((await rows(`select has_function_privilege('${role}', '管理.擋下名稱(text)', 'execute') x`))[0].x, false);
});

test("後台回報：帶得到那一筆的 key 和當時的內容；處理結果只收三種", { skip }, async () => {
  const { pg } = await setup();
  const cut = (f: string, from: string, to: string) => { const s = file(f), i = s.indexOf(from); assert.ok(i >= 0, from); return s.slice(i, s.indexOf(to, i) + to.length); };
  await pg.exec("create table juango_dev_reports (id bigserial primary key, user_id uuid, app text, version text, build text, message text, platform text, done_at timestamptz, created_at timestamptz default now())");
  await pg.exec(cut("23_聯絡表單.sql", "create table if not exists public.contact_messages", ");\n") + "alter table contact_messages add column done_at timestamptz");
  await pg.exec(cut("57_監控後台.sql", "CREATE OR REPLACE FUNCTION public.juango_monitor_reports", "$function$;"));
  await pg.exec(cut("56_申請自動化.sql", "create or replace function public.admin_report_status", "$$;"));
  await pg.exec("create schema storage; create table storage.objects (bucket_id text, name text, id uuid, metadata jsonb)");
  await pg.exec(file("63_後台資料編輯.sql"));
  await pg.exec(`insert into juango_word_reports (user_id, word, kind, note, snapshot, platform) values ('${A}', 'surveyor', 'other', '沒翻譯', '{"term":"surveyor","meanings":[]}', 'android');
    insert into juango_dev_reports (message, app) values ('壞了', 'juango');
    insert into contact_messages (topic, app, message, nickname, email) values ('bug', 'juango', '測試訊息內容', '丙', 'c@example.com')`);
  const one = async (q: string, a: unknown[] = []) => ((await pg.query(`select ${q} x`, a)).rows[0] as any).x;
  const list = (await one("juango_monitor_reports(25, 0)")).rows as any[];
  assert.equal(list.length, 3);
  for (const r of list) {
    const row = await one("admin_data_row($1, $2)", [r.table, r.key]);
    assert.equal(String(row?.v.id), String(r.id), r.table);   // key 對得到同一筆，後台才打得開、刪得掉
  }
  assert.deepEqual(list.map((r) => r.status), ["pending", "pending", "pending"]);
  const w = list.find((r) => r.kind === "單字回報");
  assert.deepEqual([w.report_kind, w.note, w.snapshot.term, w.status], ["other", "沒翻譯", "surveyor", "pending"]);
  assert.equal(await one("admin_report_status($1, 'fixed')", [w.id]), "ok");
  assert.equal((await one("juango_monitor_reports(25, 0)")).word_pending, 0);
  assert.equal(await one("admin_report_status(999, 'fixed')"), "gone");
  await assert.rejects(one("admin_report_status($1, 'x')", [w.id]), /check/);
});
