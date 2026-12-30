// 資料庫的介面：handler 只用到這些，測試時換成假的。真的由 client.ts 用 service role 建立。
export type Rpc = (fn: string, args?: Record<string, unknown>) => Promise<{ data: unknown; error: { message: string } | null }>;
export type Db = {
  rpc: Rpc;
  signedUpload: (path: string) => Promise<{ url: string } | null>;
  removeFiles: (paths: string[]) => Promise<void>;
  // 刪任一個 bucket 的檔案，失敗時丟錯誤（account-cleanup 用）
  removeFrom?: (bucket: string, paths: string[]) => Promise<void>;
  // 測試版安裝檔（私人 bucket beta-builds）的簽名下載網址；filename 會變成 Content-Disposition: attachment 的檔名
  signedDownload?: (path: string, seconds: number, filename: string) => Promise<string | null>;
  // 私人 bucket 的檔案：後台看截圖的短期網址；自動審核讀內容
  signedView?: (bucket: string, path: string, seconds: number) => Promise<string | null>;
  readFile?: (bucket: string, path: string) => Promise<Uint8Array | null>;
};
