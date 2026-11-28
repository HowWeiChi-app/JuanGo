// GET beta-download?t=<token>[&app=bango]：官網下載頁用 location.href 導過來（瀏覽器直接開，不帶 JWT，部署要加 --no-verify-jwt）。
//   token 有效 → 先標成已用，再 302 到私人 bucket beta-builds 裡 IPA 或 APK 的簽名網址（60 秒有效，Content-Disposition: attachment）。
//   用過、過期、無效 → 302 回那個 App 的下載頁 ?link=used|expired|invalid（App 以資料庫為準，查不到才看網址的 app）。
//   出錯（資料庫、Storage、沒設定安裝檔路徑）→ ?link=error，而且 token 會還原成沒用過（官網說「連結還可以再用」）。
// 安裝檔路徑在 secrets：BETA_IPA_PATH、BETA_APK_PATH（捲字）、BETA_BANGO_IPA_PATH、BETA_BANGO_APK_PATH（校板）（bucket 裡的路徑，例如 JuanGo-0.2.1.ipa），下載檔名用路徑最後一段。
import { type Env, sha256 } from "../_shared/http.ts";
import { type AppId, appOf, APPS, SIGNED_SECONDS } from "../_shared/beta-rules.ts";
import { TOKEN } from "../_shared/rules.ts";
import type { Db } from "../_shared/db.ts";

type Use = { app?: string | null } & ({ status: "ok"; os: "ios" | "android" } | { status: "used" | "expired" | "invalid" });

function go(location: string): Response {
  return new Response(null, { status: 302, headers: { Location: location, "Cache-Control": "no-store", "Referrer-Policy": "no-referrer" } });
}
const back = (why: "used" | "expired" | "invalid" | "error", app: AppId) => go(`${APPS[app].page}?link=${why}`);

export async function handle(req: Request, db: Db, env: Env): Promise<Response> {
  // 只有 GET 會用掉 token；HEAD（連結預覽、檢查網址的工具）不會
  if (req.method !== "GET") return new Response(null, { status: req.method === "HEAD" ? 204 : 405, headers: { "Cache-Control": "no-store" } });
  const q = new URL(req.url).searchParams;
  const t = q.get("t") ?? "", hint = appOf(q.get("app")) ?? "juango";
  if (!TOKEN.test(t)) return back("invalid", hint);
  const hash = await sha256(t);

  const r = await db.rpc("beta_use_token", { p_token_hash: hash });
  if (r.error || !r.data) return back("error", hint);
  const u = r.data as Use;
  if (u.status !== "ok") return back(u.status === "used" || u.status === "expired" ? u.status : "invalid", appOf(u.app) ?? hint);

  // 22 還沒跑的資料庫不會回 app，那時只有捲字的申請
  const app = appOf(u.app) ?? "juango";
  const path = env(u.os === "ios" ? APPS[app].ipa : APPS[app].apk);
  const url = path && db.signedDownload ? await db.signedDownload(path, SIGNED_SECONDS, path.split("/").pop()!) : null;
  if (!url) {
    await db.rpc("beta_unuse_token", { p_token_hash: hash });
    return back("error", app);
  }
  return go(url);
}
