// 可疑異動 email 通知（supabase/14_異動紀錄.sql）。pg_cron 每 10 分鐘呼叫一次：
// 上次之後有可疑異動才推播到捲字 Adm，並且一定寄信到 ALERT_EMAIL（沒設就寄到 GMAIL_USER）；一般的異動不寄。
// 不用驗證身分（verify_jwt = false）：誰叫都只會把可疑異動寄給開發者，3 分鐘內重叫不會再寄。
import { brevo } from "../_shared/brevo.ts";
import { serviceDb } from "../_shared/client.ts";
import { tell } from "../_shared/tell.ts";

type Row = {
  at: string; tbl: string; op: string; id: string | null; name: string | null; role: string | null;
  ip: string | null; row: string | null; changed: string | null; reason: string | null;
};

const ops: Record<string, string> = { INSERT: "新增", UPDATE: "修改", DELETE: "刪除" };
const roles: Record<string, string> = { anon: "沒登入", authenticated: "登入的使用者", service_role: "伺服器金鑰" };
const esc = (s: string) => s.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]!);

function line(r: Row): string {
  const who = r.id ? `${r.name ?? ""}（${r.id}）` : roles[r.role ?? ""] ?? `後台／排程（${r.role}）`;
  const what = `${ops[r.op] ?? r.op} ${r.tbl.replace(/^public\./, "")}${r.row ? ` ${r.row}` : ""}`;
  const cols = r.changed ? `：${r.changed}` : "";
  const ip = r.ip ? ` IP ${r.ip}` : "";
  return `⚠️ ${r.reason}｜${r.at} ${who} ${what}${cols}${ip}`;
}

Deno.serve(async () => {
  const mail = brevo((k) => Deno.env.get(k), fetch, "捲字 JuanGo 監控");
  const to = Deno.env.get("ALERT_EMAIL") ?? Deno.env.get("GMAIL_USER");
  // 先確認寄得出去再取資料：audit_alert_take 取過的就不會再回傳
  if (!mail || !to) return new Response("mail not set", { status: 500 });

  const db = serviceDb(), env = (k: string) => Deno.env.get(k);
  const { data: got, error } = await db.rpc("audit_alert_take");
  const data = got as { rows?: Row[]; bursts?: { id: string | null; name: string | null; ip: string | null; n: number }[] } | null;
  if (error) return new Response(error.message, { status: 500 });
  const rows = data?.rows ?? [], bursts = data?.bursts ?? [];
  if (!rows.length && !bursts.length) return new Response("nothing suspicious");

  const lines = [
    ...bursts.map((b) => `⚠️ 短時間大量異動｜${b.id ? `${b.name ?? ""}（${b.id}）` : `IP ${b.ip}`} 這 10 分鐘改了 ${b.n} 次`),
    ...rows.map(line),
  ];
  const subject = `⚠️ 捲字資料庫：${lines.length} 筆可疑異動` + (rows.length >= 100 ? "（只列前 100 筆）" : "");
  const text = lines.join("\n") + "\n\n完整紀錄：Supabase › Table Editor › 管理 › 可疑異動、異動紀錄";
  const html = `<div style="font:14px/1.6 -apple-system,sans-serif">${
    lines.map((l) => `<div style="color:#b42318">${esc(l)}</div>`).join("")
  }<p style="color:#666">完整紀錄：Supabase › Table Editor › 管理 › 可疑異動、異動紀錄</p></div>`;

  await tell({ db, env, http: fetch, mail, to }, { title: "⚠️ 可疑異動", body: `${lines.length} 筆，內容在信裡`, open: "overview" }, { subject, text, html }, true);
  return new Response(`sent ${rows.length}`);
});
