# 官網的 Edge Function

社群活動（下面第一部分）和捲字測試版下載頁（[後半段](#捲字測試版下載頁的-edge-function)）。

## 社群活動

官網「發一篇文，免費用一年」（`free-year/`、`redeem/`）的後端。跟捲字同一個 Supabase 專案。

| 函式 | 誰呼叫 | 做什麼 |
| --- | --- | --- |
| `promo-stats` | 官網活動頁 | 剩餘名額、活動有沒有開放 |
| `promo-apply` | 官網活動頁 | 截圖的上傳網址；送出申請（重新檢查所有欄位、Turnstile、同一個 IP 每小時 5 次、同 Email 或同一篇貼文只能一次） |
| `promo-claim` | 官網兌換頁 | 用啟用信裡的 token 和捲字登入的 Email，直接開一年捲字 Pro（`73_活動直接開Pro.sql`）；一個 token、一個帳號都只能領一次 |
| `promo-send` | 開發者自己 | 寄啟用信給審核通過的申請；活動結束 90 天後清資料 |

邏輯在各資料夾的 `handler.ts`，`index.ts` 只是進入點。檢查規則在 `_shared/rules.ts`，跟官網的 `site/js/promo-api.js` 一樣。

## 測試

```bash
node --test supabase/functions/test/
```

資料庫用記憶體裡的假資料，行為照 `supabase/17_社群活動.sql`（社群活動）和 `supabase/21_測試版下載.sql`（測試版，`test/beta.test.ts`）。SQL 本身要在 Supabase 上跑過才算測過。

## 第一次設定

1. Supabase › SQL Editor 執行 `supabase/17_社群活動.sql`（建表、私人 bucket `promo-proofs`、函式）。
2. 決定期間和名額後新增活動：`insert into promo_campaigns (id, quota, starts_at, ends_at) values ('social_2026', 200, …, …);`
3. 執行 `supabase/73_活動直接開Pro.sql`（直接開 Pro，不用兌換碼），再執行 `supabase/25_刪帳號清資料.sql` 和 `supabase/75_活動清資料.sql`（自動刪除個資）。
4. 設定 secrets（Dashboard › Edge Functions › Secrets）：

   | 名稱 | 內容 |
   | --- | --- |
   | `TURNSTILE_SECRET_KEY` | Cloudflare Turnstile 的 secret key（site key 填在官網 `pages.py` 的 `BACKEND`） |
   | `PROMO_IP_SALT` | 任意長字串，IP 只存加鹽後的雜湊 |
   | `PROMO_ADMIN_SECRET` | 至少 24 個字元，呼叫 `promo-send` 時放在 `x-admin-secret` header |
   | `BREVO_API_KEY` | 寄信用。Brevo › SMTP & API › API keys，`xkeysib-` 開頭（不是 SMTP key）。寄件人是 `no-reply@howweichi.me`，網域要先在 Brevo 驗證 |
   | `PROMO_FROM_NAME` | 選填，寄件人名稱，預設 `HowWeiChi` |

   `SUPABASE_URL` 和 `SUPABASE_SERVICE_ROLE_KEY` 是 Supabase 自動提供的，不用設。

   Brevo 免費方案一天 300 封，`promo-send` 每次最多 50 封。
5. 部署（要先安裝 Supabase CLI 並 `supabase link`）。官網呼叫的三個不檢查 JWT：

   ```bash
   supabase functions deploy promo-stats --no-verify-jwt
   supabase functions deploy promo-apply --no-verify-jwt
   supabase functions deploy promo-claim --no-verify-jwt
   supabase functions deploy promo-send
   ```

6. 官網 `pages.py` 的 `BACKEND` 填 `functions_url`（`https://<project>.supabase.co/functions/v1`）、`anon_key`、`turnstile_site_key`、兩個 App 的 Apple ID，重新 build。填了以後官網就不是預覽模式。

## 審核和寄信

平常在後台 › 審核：AI 會先看截圖寫建議（`auto-review`），打開貼文確認後按「核准並寄信」。下面是後台不能用時的做法。

1. Dashboard › Table Editor › `promo_claims`，打開貼文連結確認，把 `status` 改成 `approved` 或 `rejected`。
2. 寄信（先用 `dry_run` 看會寄給誰）：

   ```bash
   curl -X POST https://<project>.supabase.co/functions/v1/promo-send \
     -H "Authorization: Bearer <service role key>" -H "x-admin-secret: <PROMO_ADMIN_SECRET>" \
     -H "Content-Type: application/json" -d '{"action":"send","dry_run":true}'
   ```

   拿掉 `dry_run` 就會真的寄。寄失敗的會退回 `approved`，下次再寄。
3. 活動結束 90 天後會自動刪除申請資料和截圖（`75_活動清資料.sql`，每天檢查）。要手動刪：`-d '{"action":"cleanup"}'`。

# 捲字測試版下載頁的 Edge Function

零記下載頁（`download/lingo/`）共用這三個函式，差別看下面「[加上零記](#加上零記)」。

官網 [捲字測試版下載頁](https://howweichi.me/download/juango/)（`download/juango/`）和申請者後台（只在本機）的後端。網站那邊是 `js/beta-api.js`、`beta-form.js`、`beta-admin.js`，檢查規則在 `_shared/beta-rules.ts`，兩邊要一起改。

| 函式 | 誰呼叫 | 做什麼 |
| --- | --- | --- |
| `beta-signup` | 官網下載頁 | 重新檢查來源、Email、暱稱、手機，隱藏欄位、Turnstile、同一個 IP 每小時 10 次；存申請（同 Email 是更新），回傳只能用一次、30 分鐘有效的 token；第一次申請寄信通知開發者 |
| `beta-download` | 官網下載頁（`location.href` 導過去） | `?t=<token>`：先標成已用，再轉到私人 bucket `beta-builds` 裡 IPA 或 APK 的簽名網址（60 秒、`Content-Disposition: attachment`）；用過、過期、無效、出錯轉回下載頁 `?link=used\|expired\|invalid\|error`（`error` 時 token 會還原） |
| `beta-admin` | 官網後台 | `x-admin-key` 比對 `BETA_ADMIN_KEY`；`list` 列出申請者，`grant` 一鍵開捲字 Pro（RevenueCat ＋ `entitlements`，寄信通知），`invite` 寄 Android 封測邀請信（先在 Play Console 手動加進名單；回信帶 `CONTACT_FROM`，寄成功才記 `play_invited_at`）；審核分頁的 `reviews`、`book`、`name`、`promo`、`promo_proof` |
| `auto-review` | pg_cron，每 10 分鐘 | 申請自動處理，見「[申請自動處理](#申請自動處理auto-review)」 |

錯誤都是 `{ error, message, field? }`。`error`：`invalid`、`bot`、`rate`、`unauthorized`、`not_found`、`no_account`、`revenuecat`、`config`、`server`。

## 第一次設定（測試版）

1. Supabase › SQL Editor 執行 `supabase/21_測試版下載.sql`（建表、私人 bucket `beta-builds`、函式）。要在 `07_排位賽.sql` 之後，可以重跑。
2. Dashboard › Storage › `beta-builds` 上傳 `dist/release/` 裡的 `JuanGo-0.2.1.ipa` 和 `JuanGo-0.2.1.apk`（`bash tools/發版.sh` 產生的，檔名不要改；這就是使用者下載到的檔名，跟官網安裝說明的 `JuanGo-<版本>.ipa/.apk` 一樣）。直接放在 bucket 最上層。免費方案單檔上限 50MB。
3. 設定 secrets（Dashboard › Edge Functions › Secrets）：

   | 名稱 | 內容 |
   | --- | --- |
   | `BETA_IPA_PATH` | `JuanGo-0.2.1.ipa`（`beta-builds` 裡的檔名） |
   | `BETA_APK_PATH` | `JuanGo-0.2.1.apk`（`beta-builds` 裡的檔名） |
   | `BETA_ADMIN_KEY` | 後台密碼，至少 16 個字元，在本機後台輸入。太短的話後台會顯示「BETA_ADMIN_KEY 太短」。產生一組：`openssl rand -base64 18` |
   | `REVENUECAT_SECRET_KEY` | RevenueCat › Project settings › API keys 的 **Secret** key（`sk_` 開頭，v1）。內容不對時開 Pro 會失敗，log 會寫「REVENUECAT_SECRET_KEY 內容不對」 |
   | `TURNSTILE_SECRET_KEY`、`PROMO_IP_SALT` | 跟社群活動共用，設過就不用再設 |
   | `BREVO_API_KEY` | 跟社群活動共用；沒設的話照樣能申請、開 Pro，只是不寄信 |
   | `BETA_NOTIFY_EMAIL` | 選填，通知信寄到哪裡，沒設就寄到 `GMAIL_USER`（現在只當收件地址用，不再用 Gmail 寄信） |

   沒設好的話官網會顯示「後端還沒設定好（缺少 Secrets）」（`config`）。

   可以用 CLI 一次設：

   ```bash
   supabase secrets set BETA_IPA_PATH=JuanGo-0.2.1.ipa BETA_APK_PATH=JuanGo-0.2.1.apk \
     BETA_ADMIN_KEY='<至少 16 個字元>' REVENUECAT_SECRET_KEY='<換成真的 sk_ 金鑰>'
   ```

4. 部署。`beta-signup`、`beta-download` 是官網和瀏覽器直接打開的，不檢查 JWT：

   ```bash
   supabase functions deploy beta-signup --no-verify-jwt
   supabase functions deploy beta-download --no-verify-jwt
   supabase functions deploy beta-admin
   ```

   `beta-admin` 的權限是 `x-admin-key`。如果後台出現「連不上伺服器」，而且瀏覽器主控台看到 OPTIONS 回 401，就是預檢被 JWT 檢查擋下來了，改用 `supabase functions deploy beta-admin --no-verify-jwt` 重新部署。

## 換新版本

上傳新的 IPA／APK 到 `beta-builds`，改 `BETA_IPA_PATH`、`BETA_APK_PATH`，再改官網 `pages.py` 裡 `beta` 的版本號。不用重新部署函式。

## 加上零記

照這個順序做，捲字下載頁中途不會壞：

1. Supabase › SQL Editor 執行 `supabase/21_測試版下載.sql`。
2. `beta-builds` 上傳兩個檔（檔名不要改）：零記的 `dist/release/LinGo-<版本>.ipa`（零記只有 iOS，不用傳 APK；`BETA_LINGO_APK_PATH` 可以不設）。之後的版本 `bash tools/build_release.sh` 直接產生在 `dist/release/`；目前的 0.1.0 用 `dist/release-arm64/LinGo-0.1.0.apk`（`dist/release/` 裡那個是約 67MB 的舊通用版，超過單檔上限 50MB）。
3. 設定 secrets：

   ```bash
   supabase secrets set BETA_LINGO_IPA_PATH=LinGo-0.1.0.ipa BETA_LINGO_APK_PATH=LinGo-0.1.0.apk
   ```

4. 重新部署三個函式（指令跟上面「第一次設定」第 4 步一樣）。
5. 官網一起推上零記的隱私權政策段落（`privacy/#beta-lingo`，已寫在 `site/`）。
6. 官網 `js/beta-api.js` 的 `LINGO_READY` 改成 `true`，拿掉 `download/lingo/index.html` 的 `noindex`，下載按鈕改連 `/download/lingo/`。

零記沒有捲字 Pro，後台只列出申請者，不能一鍵開通。

## 一鍵開 Pro 怎麼運作

1. 用申請的 Email 找 `auth.users` 裡的捲字帳號。找不到 → `no_account`（請對方先用這個 Email 在 App 登入一次）。
2. 呼叫 RevenueCat `POST /v1/subscribers/{Supabase user id}/entitlements/juango_pro/promotional`（`end_time_ms` = 現在 ＋ 3 個月，跟 `docs/帳號與資料庫管理.md`「開 Pro」的 `interval '3 months'` 一樣；要改長度，改 `_shared/beta-grant.ts` 的 `PRO_MONTHS`、`56_申請自動化.sql` 的 `interval '3 months'` 和那份文件）。到期日第一次就存在 `pro_expires_at`，重試都用同一個。失敗 → `revenuecat`，什麼都不改，可以再按。
3. 寫進 `entitlements`（`source = promo`、`product_id = beta_tester`）。App 目前還沒接 RevenueCat SDK，看的是這張表；之後接上時，App 要用 Supabase user id 當 RevenueCat 的 App User ID（`logIn(user.id)`），兩邊才會對得起來。
4. 寄信通知。已經開過的再按一次，不會重複送。

## 申請自動處理（auto-review）

`56_申請自動化.sql` 每 10 分鐘呼叫一次，三件事各自獨立，一件失敗不影響其他。

| 項目 | 自動做的 | 留給人的 |
| --- | --- | --- |
| 測試版申請 | Email 驗證過、登入過、有捲字資料（玩家或備份）的帳號開 3 個月 Pro 並寄信；每個帳號一次，一天最多 20 個 | 排不進去的每個通知一次、隔天繼續；Android 加入 Play 測試名單 |
| 課本投稿 | AI 看書名、課次和單字：沒問題公開，有問題退回（原因是固定句子） | 不確定、AI 沒回應、同一課已經公開過的：寄信，到後台 › 審核決定 |
| 社群活動 | AI 看截圖寫建議 | 核准或退回；核准就寄啟用信 |

- 使用者送出回報、檢舉、投稿、活動申請時，資料庫會馬上叫一次 `auto-review`，另外每 10 分鐘一次；通知開發者的每件事只送一次（`72_即時通知.sql`，**比 `auto-review` 先跑**）。
- 課本投稿每人每天最多請 AI 看 10 份、全部 100 份，收回再投也算，超過的隔天再看。
- 只送書名、課次、單字和截圖給 AI，不帶帳號和 Email。
- 重複呼叫、同時執行、中途失敗都由資料庫擋：先佔名額再開，正在處理的 5 分鐘內別人不能動，人已經決定的不會被 AI 改掉。
- 暫停：`select cron.unschedule('auto-review');`，恢復就重跑 56。
- 部署順序：`14_異動紀錄.sql` 的 `管理.audit_reason`（只換這個函式；放行自動處理的寫入，不然每次都會寄可疑異動）→ `56` → `57_監控後台.sql` → `beta-admin`、`promo-send` → `supabase functions deploy auto-review --no-verify-jwt`。新版 `beta-admin` 要用 56 的 `beta_manual_claim`，不能先部署。
- 測試：`test/auto-review.test.ts`、`test/monitor-sql.test.ts` 用 PGlite 跑真的 SQL，設定方法見 `test/store-sql.test.ts`。

## 社群活動上線前要確認

- Email 最後一句續訂說明（`promo-send/handler.ts` 的 `RENEW_LINE`）要跟商店兌換碼的實際設定一致。
- 兌換網址格式（官網 `js/redeem.js` 的 `storeUrl`）用 Apple 和 Google 的文件再確認一次。

## 官網聯絡表單

| 函式 | 誰呼叫 | 做什麼 |
| --- | --- | --- |
| `contact-send` | 官網 `/contact/` | 檢查欄位、Turnstile、同一個 IP 每小時 5 次；存進 `contact_messages`，寄通知信（按回覆就是回給填表單的人） |

通知信走 Brevo（`BREVO_API_KEY`），寄件人是 `contact@howweichi.me`（不用 no-reply；要換就設 `CONTACT_FROM`）。沒設的話訊息照樣會存，只是不寄信。

部署：先在 SQL Editor 跑 `supabase/23_聯絡表單.sql`（要先跑過 21），再 `supabase functions deploy contact-send --no-verify-jwt`。Secrets 另外沿用上面的 `TURNSTILE_SECRET_KEY`、`PROMO_IP_SALT`，通知信寄到 `BETA_NOTIFY_EMAIL`（沒設就寄到 `GMAIL_USER`）。最後把官網 `js/contact-form.js` 的 `CONTACT_READY` 改成 `true`。

超過一年的訊息每天清一次（pg_cron），有人送出表單時也會清。

## 單字上限提醒信

| 函式 | 誰呼叫 | 做什麼 |
| --- | --- | --- |
| `quota-warn` | pg_cron 每小時 | 寄三封提醒：開始超過當下、剩 7 天、剩 1 天。寄成功才記下來，失敗一小時後再試 |

超過的人由 App 呼叫 `quota_report` 回報（要登入）；只有 Pro 到期過的帳號有寬限期和提醒信。有 Pro 或刪到 1000 個以下就不再寄，刪掉再匯入不會重新算 30 天，要再訂閱一次才會重算。信走 Brevo（`BREVO_API_KEY`）。

部署：先 `supabase functions deploy quota-warn --no-verify-jwt`，再到 SQL Editor 跑 `supabase/24_單字上限提醒.sql`（會建立排程）。順序反過來的話，第一次排程呼叫會失敗，下一個小時就正常。

商店訂閱由 [`revenuecat-webhook`](#商店訂閱revenuecat-webhook) 寫進資料庫，`has_pro` 才知道哪些人不用寄。

## 推播公告（push-announce）

在 `juango_announcements` 新增一列 → 排程每分鐘看一次 → `push-announce` → Apple（APNs）／Google（FCM v1）→ 手機。
平常在後台的「公告」分頁發（`58_後台公告.sql` ＋ `beta-admin`）：先發給開發帳號，至少一支手機收到了才能發給所有人，可以預約。
不經後台也行：新的公告預設只推給開發帳號（`audience = 'dev'`），自己看過再改成 `'all'`，寫法在 `supabase/46_推播公告.sql` 開頭。

要先準備（都要帳號擁有者自己做）：

1. Apple Developer › Identifiers：`me.howweichi.juango` 和 `me.howweichi.juango.dev` 都勾 Push Notifications。
2. Apple Developer › Keys：建一把 APNs 金鑰，環境選 **Sandbox & Production**（只選一種的話，另一種手機會讓整則公告停住）。`.p8` 只能下載一次。
3. Firebase 主控台：建專案，加入 Android App `me.howweichi.juango` 和 `me.howweichi.juango.dev`，下載 `google-services.json` 放到 `android/`（不進 git），再跑 `bash tool/產生Android專案.sh`。
4. Firebase › 專案設定 › 服務帳戶：產生私密金鑰（JSON）。
5. Supabase › Edge Functions › Secrets：

| 名稱 | 內容 |
| --- | --- |
| `APNS_KEY` | `.p8` 檔的全部內容 |
| `APNS_KEY_ID` | 金鑰的 Key ID |
| `APNS_TEAM_ID` | Apple 團隊 ID |
| `FCM_SERVICE_ACCOUNT` | 服務帳戶 JSON 的全部內容 |

部署：先 `supabase functions deploy push-announce --no-verify-jwt`，再到 SQL Editor 跑 `supabase/46_推播公告.sql`（會建立排程）。
金鑰不對時公告會停下來，原因寫在 `管理.推播公告` 的「錯誤」，修好後 3 分鐘內自動接著送，已經收到的手機不會再收一次。
自己簽名安裝的 IPA 沒有推播權限，收不到公告。

## 商店訂閱（revenuecat-webhook）

App Store／Google Play → RevenueCat → `revenuecat-webhook` → `juango_store_apply`（`29_商店訂閱.sql`）→ `user_subscriptions` → `my_account()` 的 `plan`／`expires_at`。

| 事件 | 寫成 |
| --- | --- |
| 購買、續訂、恢復續訂、延長、撤銷退款 | `active`，到期日用商店給的 |
| 取消續訂 | `canceled`，用到到期日 |
| 扣款失敗 | `grace`，到寬限期結束 |
| 到期 | `expired` |
| 退款 | `refunded`，馬上失效 |
| 轉移帳號（在另一個帳號恢復購買） | 商店紀錄搬到新帳號 |
| `juango.pass_180` | 每買一次一列、180 天，接在訂閱、送的 Pro 和前一包後面。測試購買（TestFlight、App 審核）每次只給 1 天、不累加 |
| `juango.tip.mars` | 每次一列，不解鎖，只有贊助者徽章 |

同一個事件只處理一次，晚到的舊事件不蓋掉新狀態。紀錄在 `juango_store_events`；`result = 'no_user'` 是事件裡沒有任何 Supabase user id（App 要登入才能買，但在商店 App 裡直接兌換或購買還是可能遇到），**不會自動補上**：

```sql
select * from juango_store_events where result = 'no_user' order by received_at desc;
```

### 部署

1. App Store Connect、Google Play Console 建好商品：`juango.pro_monthly`、`juango.pro_yearly`、`gos.pro_monthly`、`gos.pro_yearly`、`juango.pass_180`、`juango.tip.mars`。
2. RevenueCat 開專案，加 iOS 和 Android App（都是 `me.howweichi.juango`），照它的說明填商店憑證，並打開 **App Store Server Notifications** 和 **Google 即時開發人員通知**（沒開的話退款、到期會晚到或收不到）。
3. RevenueCat 匯入商品。entitlement `juango_pro` 只掛四個訂閱（衝刺包掛上去會永久解鎖；後端看商品 ID，不看 entitlement）。
4. Supabase › SQL Editor 依序執行 `12_訂閱.sql`、`16_對戰權限.sql`、`29_商店訂閱.sql`、`30_認領匿名購買.sql`。
5. 自己產生 webhook 密鑰（`openssl rand -hex 32`，前面加 `Bearer `），在 Dashboard › Edge Functions › Secrets 新增 `REVENUECAT_WEBHOOK_AUTH` = `Bearer <那串>`。選填 `STORE_SANDBOX=ignore`：不寫沙盒購買（App 審核和 TestFlight 用的是沙盒，審核期間不要設）。
6. 部署（RevenueCat 沒有 Supabase JWT，所以不檢查 JWT）：

   ```bash
   supabase functions deploy revenuecat-webhook --no-verify-jwt
   ```

7. RevenueCat › Integrations › Webhooks（可能需要付費方案）：URL `https://<project>.supabase.co/functions/v1/revenuecat-webhook`，Authorization header 填跟第 5 步一模一樣的值。
8. 送測試事件，應該回 200 `{"result":"ignored"}`。再用沙盒帳號實測：訂閱、取消、退款、衝刺包買兩次、贊助。特別確認 Google Play 的衝刺包（預付方案）送來的事件有寫成 `prepaid`，這點 RevenueCat 文件沒寫清楚。

### App 端

兩邊用 RevenueCat SDK（iOS：Swift Package `purchases-ios-spm`；Android：`purchases_flutter`），不登入也能購買：沒登入用 RevenueCat 匿名 ID（紀錄跟著 Apple／Google 帳號），登入後 App User ID 是 Supabase user id。手機上有匿名購買時先問要不要合併；同意後 SDK `logIn`＋`syncPurchases`，再呼叫 `juango_store_claim(匿名 ID)` 把先前記成 `no_user` 的事件認領到帳號。價格一律顯示商店回傳的當地價格。要自己填 **公開** 金鑰（RevenueCat › Project settings › API keys；`sk_` 密鑰絕對不要放進 App），空的時候 App 顯示「商店還沒開通」：

| 檔案 | 常數 | 金鑰 |
| --- | --- | --- |
| `ios/JuanGo/Pro.swift` | `ProStore.apiKey` | `appl_…` |
| `android/lib/pro.dart` | `revenueCatKey` | `goog_…` |

- App Store Connect：`juango.pass_180` 是非續訂型訂閱、`juango.tip.mars` 是消耗型；四個訂閱放同一個訂閱群組，GOs 排在捲字上面。RevenueCat 要上傳 In-App Purchase Key。
- Google Play：衝刺包建議建成**一次性商品**（可重複購買）。App 也接受訂閱底下的預付方案，但再買一次的流程要實測。贊助是一次性商品。
- 在 RevenueCat 把這兩個一次性商品設成消耗型，才能重複購買。
- 送審前核對官網隱私權政策和兩家商店的隱私申報有包含 RevenueCat（購買紀錄、使用者 ID）。

### 測試

`node --test supabase/functions/test/` 測事件整理；真的跑 SQL 的 `store-sql.test.ts` 要另外給 PGlite（不設就略過）：

```bash
npm install --prefix /tmp/pglite @electric-sql/pglite
```

```bash
PGLITE=/tmp/pglite/node_modules/@electric-sql/pglite/dist/index.js node --test supabase/functions/test/
```

## 刪帳號後清資料

| 函式 | 誰呼叫 | 做什麼 |
| --- | --- | --- |
| `account-cleanup` | pg_cron 每小時 | 從 Storage 刪掉清單裡的檔案（課文照片、活動截圖），刪成功才從清單拿掉，失敗下一個小時再試 |

資料庫的部分在刪帳號當下就做完（`auth.users` 的觸發器）：同一個 Email（要驗證過）的測試版申請和聯絡訊息刪除；活動申請還沒領代碼的刪除，寄過啟用連結的只留 Email 和貼文網址的雜湊值（擋重複領取，活動結束 90 天後刪除）。清不掉時不會擋下刪帳號，只在 Postgres log 留下 `account_cleanup` 警告。

部署：先 `supabase functions deploy account-cleanup --no-verify-jwt`，再到 SQL Editor 跑 `supabase/25_刪帳號清資料.sql`。第一次執行也會清掉以前刪掉的帳號留下的課文照片（Email 資料認不出是誰的，要手動刪）。

跑完後用一個測試帳號確認：拍一頁課文 → 刪除帳號 → 一小時內 Storage 的 `textbook-pages` 裡那個資料夾要不見。

