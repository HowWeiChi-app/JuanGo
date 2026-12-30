// 真正的 Supabase client（service role，只在 Edge Function 裡用）。
import { createClient } from "npm:@supabase/supabase-js@2";
import type { Db } from "./db.ts";

/** proof：後台函式的暗號（ADM_AUDIT_KEY），資料庫才知道是開發者自己改的、不用通知（14_異動紀錄.sql） */
export function serviceDb(proof?: string): Db {
  const url = Deno.env.get("SUPABASE_URL")!, key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const sb = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false }, ...(proof ? { global: { headers: { "x-adm-proof": proof } } } : {}) });
  const bucket = sb.storage.from("promo-proofs");
  const builds = sb.storage.from("beta-builds");
  return {
    rpc: async (fn, args) => {
      const { data, error } = await sb.rpc(fn, args ?? {});
      return { data, error: error ? { message: error.message } : null };
    },
    signedUpload: async (path) => {
      const { data, error } = await bucket.createSignedUploadUrl(path);
      return error || !data ? null : { url: data.signedUrl };
    },
    removeFiles: async (paths) => {
      for (let i = 0; i < paths.length; i += 100) await bucket.remove(paths.slice(i, i + 100));
    },
    removeFrom: async (name, paths) => {
      const { error } = await sb.storage.from(name).remove(paths);
      if (error) throw new Error(error.message);
    },
    // download: 檔名 → Storage 回應帶 Content-Disposition: attachment; filename=…，瀏覽器直接下載、不離開官網
    signedDownload: async (path, seconds, filename) => {
      const { data, error } = await builds.createSignedUrl(path, seconds, { download: filename });
      return error || !data ? null : data.signedUrl;
    },
    signedView: async (name, path, seconds) => {
      const { data, error } = await sb.storage.from(name).createSignedUrl(path, seconds);
      return error || !data ? null : data.signedUrl;
    },
    readFile: async (name, path) => {
      const { data, error } = await sb.storage.from(name).download(path);
      return error || !data ? null : new Uint8Array(await data.arrayBuffer());
    },
  };
}
