// 送到 Apple（APNs）和 Google（FCM v1）。只用標準的 fetch 和 WebCrypto，node 也能測。
export type Phone = { id: number; token: string; platform: "ios" | "android"; bundle: string; sandbox: boolean };
/** open：只有給開發者自己的通知（_shared/tell.ts）才有，點了打開後台哪一頁 */
export type Notice = { id: number; title: string; body: string; url: string | null; open?: string };
/** dead：手機已經移除 App，之後不用再送 */
export type Result = "sent" | "failed" | "dead";
export type Send = (p: Phone, n: Notice) => Promise<Result>;
export type Senders = Partial<Record<Phone["platform"], Send>>;

/** 金鑰或設定不對：每一支都會失敗，整則先停下來，不要一路送到底 */
export class SetupError extends Error {}

const b64 = (b: ArrayBuffer | Uint8Array | string): string => {
  const bytes = typeof b === "string" ? new TextEncoder().encode(b) : new Uint8Array(b);
  let s = "";
  for (const x of bytes) s += String.fromCharCode(x);
  return btoa(s).replaceAll("+", "-").replaceAll("/", "_").replace(/=+$/, "");
};

const pem = (text: string): Uint8Array<ArrayBuffer> =>
  Uint8Array.from(atob(text.replaceAll("\\n", "\n").replace(/-----[^-]+-----/g, "").replace(/\s/g, "")), (c) => c.charCodeAt(0));

async function jwt(head: object, claims: object, key: CryptoKey, alg: AlgorithmIdentifier | EcdsaParams): Promise<string> {
  const body = `${b64(JSON.stringify(head))}.${b64(JSON.stringify(claims))}`;
  return `${body}.${b64(await crypto.subtle.sign(alg, key, new TextEncoder().encode(body)))}`;
}

/** 同一個憑證重複使用，快過期才換新的 */
function cached(minutes: number, make: () => Promise<string>, now: () => number) {
  let value: Promise<string> | null = null, until = 0;
  return () => {
    if (!value || now() >= until) {
      until = now() + minutes * 60_000;
      value = make();
      value.catch(() => { value = null; });
    }
    return value;
  };
}

export function apns(key: string, keyId: string, teamId: string, http: typeof fetch, now = Date.now): Send {
  const auth = cached(40, async () => {   // Apple：20 分鐘內不可一直換新，超過 60 分鐘失效
    const k = await crypto.subtle.importKey("pkcs8", pem(key), { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
    return jwt({ alg: "ES256", kid: keyId }, { iss: teamId, iat: Math.floor(now() / 1000) }, k, { name: "ECDSA", hash: "SHA-256" });
  }, now);
  return async (p, n) => {
    const res = await http(`https://api.${p.sandbox ? "sandbox." : ""}push.apple.com/3/device/${p.token}`, {
      method: "POST",
      headers: {
        authorization: `bearer ${await auth()}`,
        "apns-topic": p.bundle,
        "apns-push-type": "alert",
        "apns-priority": "10",
        ...(n.open ? {} : { "apns-collapse-id": `announce-${n.id}` }),   // 萬一重送，手機上也只留一則
        "apns-expiration": String(Math.floor(now() / 1000) + 3 * 86_400),
      },
      body: JSON.stringify(n.open
        ? { aps: { alert: { title: n.title, body: n.body }, sound: "default", "thread-id": n.open }, open: n.open }
        : { aps: { alert: { title: n.title, body: n.body }, sound: "default" }, announcement: n.id, url: n.url ?? undefined }),
    });
    if (res.ok) { await res.body?.cancel(); return "sent"; }
    const reason = ((await res.json().catch(() => ({}))) as { reason?: string }).reason ?? "";
    if (res.status === 410 || reason === "BadDeviceToken" || reason === "DeviceTokenNotForTopic") return "dead";
    if (res.status === 403) throw new SetupError(`Apple 推播金鑰不正確（${reason}）`);
    console.error("apns", res.status, reason);
    return "failed";
  };
}

export function fcm(account: string, http: typeof fetch, now = Date.now): Send {
  const a = JSON.parse(account) as { project_id: string; client_email: string; private_key: string };
  const auth = cached(50, async () => {
    const k = await crypto.subtle.importKey("pkcs8", pem(a.private_key), { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
    const iat = Math.floor(now() / 1000), aud = "https://oauth2.googleapis.com/token";
    const assertion = await jwt({ alg: "RS256", typ: "JWT" },
      { iss: a.client_email, scope: "https://www.googleapis.com/auth/firebase.messaging", aud, iat, exp: iat + 3600 }, k, "RSASSA-PKCS1-v1_5");
    const res = await http(aud, {
      method: "POST",
      headers: { "content-type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion }).toString(),
    });
    const token = ((await res.json().catch(() => ({}))) as { access_token?: string }).access_token;
    if (!res.ok || !token) throw new SetupError(`Firebase 服務帳戶無法登入（HTTP ${res.status}）`);
    return token;
  }, now);
  return async (p, n) => {
    const data: Record<string, string> = { announcement: String(n.id), title: n.title, body: n.body };
    if (n.url) data.url = n.url;
    const res = await http(`https://fcm.googleapis.com/v1/projects/${a.project_id}/messages:send`, {
      method: "POST",
      headers: { authorization: `Bearer ${await auth()}`, "content-type": "application/json" },
      body: JSON.stringify({
        message: {
          token: p.token, data, notification: { title: n.title, body: n.body },
          android: { priority: "HIGH", ttl: "259200s", notification: { channel_id: "announcements", tag: `announce-${n.id}` } },
        },
      }),
    });
    if (res.ok) { await res.body?.cancel(); return "sent"; }
    if (res.status === 404) { await res.body?.cancel(); return "dead"; }
    const text = await res.text();
    if (res.status === 401 || res.status === 403) {
      // 登記時用的是另一個 Firebase 專案：只有這支手機有問題
      if (text.includes("SENDER_ID_MISMATCH")) return "dead";
      throw new SetupError(`Firebase 沒有推播權限（HTTP ${res.status}）`);
    }
    console.error("fcm", res.status, text.slice(0, 300));
    return "failed";
  };
}

export function senders(env: (k: string) => string | undefined, http: typeof fetch): Senders {
  const out: Senders = {};
  const key = env("APNS_KEY"), id = env("APNS_KEY_ID"), team = env("APNS_TEAM_ID"), account = env("FCM_SERVICE_ACCOUNT");
  if (key && id && team) out.ios = apns(key, id, team, http);
  if (account) out.android = fcm(account, http);
  return out;
}
