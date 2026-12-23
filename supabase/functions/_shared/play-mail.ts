import type { Env } from "./http.ts";

// Android 封測邀請信。內容照開發者給的範本；collab 那一段是合作邀請，只有勾選才附
export const PLAY_LINK = "https://play.google.com/apps/testing/me.howweichi.juango";
export const IG_URL = "https://www.instagram.com/howweichi.co";
/** 測試用的 Google 群組（secret PLAY_GROUP，例如 xxx@googlegroups.com）的加入頁；沒設就是 null，照舊手動加名單 */
export function groupUrl(env: Env): string | null {
  const name = /^([a-z0-9][a-z0-9._-]*)@googlegroups\.com$/i.exec(env("PLAY_GROUP")?.trim() ?? "")?.[1];
  // 開「關於」頁：群組首頁列的是會話，外人沒權限看，會先看到「你沒有此內容的存取權」
  return name ? `https://groups.google.com/g/${name}/about` : null;
}

export function playEmail(nickname: string, to: string, collab = false, group: string | null = null) {
  const intro = group ? "照下面幾步就能開始用：" : `我們已經把你的 Email（${to}）加進測試名單了，照下面幾步就能開始用：`;
  const hello = nickname ? `${nickname} 你好：` : "你好：";
  const steps = [
    ...(group ? [`用 ${to} 登入 Google，打開這個連結，按「加入群組」：${group}`] : []),
    `用手機打開這個連結：${PLAY_LINK}`,
    "按「成為測試人員」",
    "再點頁面上的 Google Play 連結，下載安裝捲字 JuanGo",
  ];
  const notes = [
    `手機上 Play 商店登入的帳號，要是 ${to}，不然會看不到 App`,
    ...(group ? ["一定要先加入群組，不然第二個連結會說你不能測試"] : []),
    "如果剛加入時 Play 商店還找不到 App，等幾分鐘再試一次就好",
  ];
  const collabText = "另外，我們誠摯希望能與您合作。若您有意願，歡迎回覆這封信告訴我們；我們不會向您收取任何費用，目標只是為學習者打造更完善的英文學習系統。感謝您的支持與協助。";
  const text = `${hello}

謝謝你申請捲字 JuanGo 的 Android 測試版！${intro}

${steps.join("\n")}

要注意的地方：

${notes.join("\n")}
${collab ? `${collabText}\n` : ""}
用起來有任何問題或建議，都可以直接回這封信，或私訊 IG @howweichi.co（${IG_URL}）跟我說。你的回饋對我們很重要！

謝謝你～

捲字 JuanGo 團隊`;
  const esc = (s: string) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
  const li = (xs: string[]) => `<ol>${xs.map((x) => `<li>${esc(x)}</li>`).join("")}</ol>`;
  const html = `<div style="font:16px/1.6 -apple-system,'PingFang TC',sans-serif;color:#262421">
<p>${esc(hello)}</p>
<p>謝謝你申請捲字 JuanGo 的 Android 測試版！${esc(intro)}</p>
${li(steps)}
<p>要注意的地方：</p>
${li(notes)}
${collab ? `<p>${esc(collabText)}</p>` : ""}
<p>用起來有任何問題或建議，都可以直接回這封信，或私訊 IG <a href="${IG_URL}">@howweichi.co</a> 跟我說。你的回饋對我們很重要！</p>
<p>謝謝你～</p>
<p>捲字 JuanGo 團隊</p></div>`;
  return { subject: group ? "捲字 JuanGo Android 測試版：開始使用的步驟" : "捲字 JuanGo Android 測試版：你的 Email 已加入測試名單", text, html };
}
