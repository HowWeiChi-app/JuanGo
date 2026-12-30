#!/usr/bin/env bash
# 產生 Android 專案檔（android/ 資料夾），並補上這個 App 需要的設定。做法：
# android/ 是 flutter create 自動產生的，不 commit，每次用這個腳本重新產生。
#
# 用法：在 android 資料夾裡跑  bash tool/產生Android專案.sh

set -euo pipefail
cd "$(dirname "$0")/.."

# 1. 字典和考古題：iOS 版的檔案是唯一來源，這裡只複製，不另外維護一份
mkdir -p assets
cp ../ios/JuanGo/words.json ../ios/JuanGo/exams.json ../ios/JuanGo/phrases.json ../ios/JuanGo/grammar_patterns.json ../ios/JuanGo/families.json assets/

# 1b. 插畫與段位徽章：同樣從 iOS 的 imageset 複製（單色 template，Flutter 端用主題色著色）
mkdir -p assets/illus
cp ../ios/JuanGo/Assets.xcassets/Illus*.imageset/*.svg ../ios/JuanGo/Assets.xcassets/Tier*.imageset/*.svg assets/illus/

flutter create --platforms=android --org me.howweichi --project-name juango .
# flutter create 會補一個預設測試，這個專案用不到，留著反而編譯失敗
rm -f test/widget_test.dart
grep -qs "A new Flutter project" README.md && rm README.md

python3 - android/app/src/main/AndroidManifest.xml <<'PY'
import re
import sys
path = sys.argv[1]
m = open(path, encoding="utf-8").read()

# 2. 帳號同步要連網路，每日提醒要通知權限
for perm in ["android.permission.INTERNET", "android.permission.POST_NOTIFICATIONS", "android.permission.RECEIVE_BOOT_COMPLETED"]:
    if perm not in m:
        i = m.index(">", m.index("<manifest")) + 1
        m = m[:i] + f'\n    <uses-permission android:name="{perm}"/>' + m[i:]

# 3. Android 11 以上要先宣告會用語音引擎，才念得出單字
tts = """
        <intent>
            <action android:name="android.intent.action.TTS_SERVICE" />
        </intent>"""
if "TTS_SERVICE" not in m:
    if "<queries>" in m:
        m = m.replace("<queries>", "<queries>" + tts, 1)
    else:
        m = m.replace("</manifest>", "    <queries>" + tts + "\n    </queries>\n</manifest>")

# 4. 排程通知的接收器（重開機後也要留著提醒）
receivers = """
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
            </intent-filter>
        </receiver>"""
if "ScheduledNotificationReceiver" not in m:
    m = m.replace("</application>", receivers + "\n    </application>", 1)

# 帳號登入：信件裡的連結會回到 juango://login-callback（和 iOS 版相同）
login = """
            <intent-filter>
                <action android:name="android.intent.action.VIEW"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <category android:name="android.intent.category.BROWSABLE"/>
                <data android:scheme="juango" android:host="login-callback"/>
            </intent-filter>
            <meta-data android:name="flutter_deeplinking_enabled" android:value="false"/>"""
if 'android:scheme="juango"' not in m:
    m = m.replace("</activity>", login + "\n        </activity>", 1)

# 好友和房間的連結（連結、QR code、限動圖片都用這個）：juango://friend/<好友代碼>、juango://room/<房間代碼>
share = """
            <intent-filter>
                <action android:name="android.intent.action.VIEW"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <category android:name="android.intent.category.BROWSABLE"/>
                <data android:scheme="juango" android:host="friend"/>
                <data android:scheme="juango" android:host="room"/>
                <data android:scheme="juango" android:host="group"/>
            </intent-filter>"""
if 'android:host="friend"' not in m:
    m = m.replace("</activity>", share + "\n        </activity>", 1)
# 群組邀請連結是後來加的：已經產生過的專案補上這一行
if 'android:host="group"' not in m:
    m = m.replace('<data android:scheme="juango" android:host="room"/>',
                  '<data android:scheme="juango" android:host="room"/>\n                <data android:scheme="juango" android:host="group"/>', 1)

# 分享到 Instagram 限動：要能看到 Instagram（Android 11 以上的套件可見性），並把圖片用 content:// 給它讀
ig = """
        <package android:name="com.instagram.android" />
        <intent>
            <action android:name="com.instagram.share.ADD_TO_STORY" />
            <data android:mimeType="image/*" />
        </intent>"""
if "com.instagram.share.ADD_TO_STORY" not in m:
    m = m.replace("<queries>", "<queries>" + ig, 1)
provider = """
        <provider android:name=".StoryProvider" android:authorities="${applicationId}.story"
            android:exported="false" android:grantUriPermissions="true" />"""
if ".StoryProvider" not in m:
    m = m.replace("</application>", provider + "\n    </application>", 1)

# 4b. 相機套件（拍照掃描）會帶進錄音和儲存空間權限，App 只拍照、不錄影，拿掉；沒有相機的裝置也能安裝
#     （相機權限會讓 Play 預設「一定要有後鏡頭和自動對焦」，要三個 uses-feature 都寫 required=false）
if "xmlns:tools" not in m:
    m = m.replace("<manifest ", '<manifest xmlns:tools="http://schemas.android.com/tools" ', 1)
if "RECORD_AUDIO" not in m:
    extra = """
    <uses-permission android:name="android.permission.RECORD_AUDIO" tools:node="remove"/>
    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" tools:node="remove"/>
    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" tools:node="remove"/>
    <uses-feature android:name="android.hardware.camera.any" android:required="false" tools:replace="android:required"/>
    <uses-feature android:name="android.hardware.camera" android:required="false"/>
    <uses-feature android:name="android.hardware.camera.autofocus" android:required="false"/>"""
    i = m.index(">", m.index("<manifest")) + 1
    m = m[:i] + extra + m[i:]

# 5. 桌面上顯示的名稱：中文系統是「捲字」，其他語言是 JuanGo（和 iOS 版相同）
m = re.sub(r'android:label="[^"]*"', 'android:label="@string/app_name"', m, count=1)
open(path, "w", encoding="utf-8").write(m)
print("AndroidManifest.xml 已更新")
PY

mkdir -p android/app/src/main/res/values
printf '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <string name="app_name">JuanGo</string>\n</resources>\n' \
  > android/app/src/main/res/values/strings.xml
# Android 把 values-zh 當成簡體，台灣和香港的手機要另外列出來才會顯示中文名稱
for dir in values-zh values-zh-rTW values-zh-rHK values-b+zh+Hant; do
  mkdir -p "android/app/src/main/res/$dir"
  printf '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <string name="app_name">捲字</string>\n</resources>\n' \
    > "android/app/src/main/res/$dir/strings.xml"
done

# 分享到 Instagram 限動（Meta 的「分享到限時動態」）：Flutter 端在 lib/friends.dart 的 shareToStory。
# 圖片在 App 的暫存資料夾，StoryProvider 只把那個資料夾裡的檔案唯讀給 Instagram。
cat > android/app/src/main/kotlin/me/howweichi/juango/MainActivity.kt <<'KT'
package me.howweichi.juango

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Intent
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Build
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import android.provider.Settings
import androidx.core.content.ContextCompat
import androidx.credentials.CreateCredentialResponse
import androidx.credentials.CreatePublicKeyCredentialRequest
import androidx.credentials.CreatePublicKeyCredentialResponse
import androidx.credentials.CredentialManager
import androidx.credentials.CredentialManagerCallback
import androidx.credentials.GetCredentialRequest
import androidx.credentials.GetCredentialResponse
import androidx.credentials.GetPublicKeyCredentialOption
import androidx.credentials.PublicKeyCredential
import androidx.credentials.exceptions.CreateCredentialCancellationException
import androidx.credentials.exceptions.CreateCredentialException
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import androidx.credentials.exceptions.NoCredentialException
import androidx.credentials.exceptions.domerrors.InvalidStateError
import androidx.credentials.exceptions.publickeycredential.CreatePublicKeyCredentialDomException
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // 設定 › 每日提醒：通知被關掉時，直接帶去系統的通知設定
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "juango/system").setMethodCallHandler { call, result ->
            if (call.method == "package") {   // 推播登記要知道是正式版還是 Dev（push.dart）
                result.success(packageName)
                return@setMethodCallHandler
            }
            if (call.method != "notificationSettings") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val intent = if (Build.VERSION.SDK_INT >= 26) {
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            } else {
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
            }
            try {
                startActivity(intent)
                result.success(null)
            } catch (e: Exception) {
                result.error("settings", e.message, null)
            }
        }
        // 通行密鑰（Flutter 端在 lib/cloud.dart）：Credential Manager 收 WebAuthn 的 JSON、回 JSON
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "juango/passkey").setMethodCallHandler { call, result ->
            val json = call.arguments as? String
            if (json == null || (call.method != "create" && call.method != "get")) {
                result.notImplemented()
                return@setMethodCallHandler
            }
            if (call.method == "create") createPasskey(json, result) else getPasskey(json, result)
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "juango/instagram").setMethodCallHandler { call, result ->
            if (call.method != "shareStory") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val name = File(call.argument<String>("path") ?: "").name
            val appId = call.argument<String>("appId") ?: ""
            val uri = Uri.parse("content://$packageName.story/$name")
            val pkg = "com.instagram.android"
            if (packageManager.getLaunchIntentForPackage(pkg) == null) {
                result.success("notInstalled")
                return@setMethodCallHandler
            }
            // 依序試：1. Meta 文件上的 ADD_TO_STORY（要 App ID）。2. Instagram 自己的「限時動態」圖片分享入口（不用 ID；
            // 類別名稱不在文件裡，所以每次用名稱找）。都開不起來就讓 Flutter 端跳系統分享選單
            val send = Intent(Intent.ACTION_SEND).setType("image/png").setPackage(pkg)
            val entry = packageManager.queryIntentActivities(send, 0)
                .firstOrNull { it.activityInfo.name.contains("StoryShare") }?.activityInfo
            val tries = listOfNotNull(
                Intent("com.instagram.share.ADD_TO_STORY").setPackage(pkg).setDataAndType(uri, "image/png")
                    .putExtra("source_application", appId).takeIf { appId.isNotEmpty() },
                entry?.let { send.setClassName(it.packageName, it.name).putExtra(Intent.EXTRA_STREAM, uri) })
            grantUriPermission(pkg, uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            val opened = tries.any {
                try {
                    startActivity(it.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
                    true
                } catch (e: Exception) {
                    false
                }
            }
            result.success(if (opened) "opened" else "noEntry")
        }
    }

    private fun createPasskey(json: String, result: MethodChannel.Result) {
        CredentialManager.create(this).createCredentialAsync(
            this, CreatePublicKeyCredentialRequest(json), null, ContextCompat.getMainExecutor(this),
            object : CredentialManagerCallback<CreateCredentialResponse, CreateCredentialException> {
                override fun onResult(response: CreateCredentialResponse) {
                    if (response is CreatePublicKeyCredentialResponse) result.success(response.registrationResponseJson)
                    else result.error("passkey", response.type, null)
                }

                override fun onError(e: CreateCredentialException) {
                    val code = when {
                        e is CreateCredentialCancellationException -> "cancel"
                        e is CreatePublicKeyCredentialDomException && e.domError is InvalidStateError -> "exists"
                        else -> "passkey"
                    }
                    result.error(code, "${e.type} ${e.errorMessage ?: ""}", null)
                }
            })
    }

    private fun getPasskey(json: String, result: MethodChannel.Result) {
        CredentialManager.create(this).getCredentialAsync(
            this, GetCredentialRequest(listOf(GetPublicKeyCredentialOption(json))), null,
            ContextCompat.getMainExecutor(this),
            object : CredentialManagerCallback<GetCredentialResponse, GetCredentialException> {
                override fun onResult(response: GetCredentialResponse) {
                    val c = response.credential
                    if (c is PublicKeyCredential) result.success(c.authenticationResponseJson)
                    else result.error("passkey", c.type, null)
                }

                override fun onError(e: GetCredentialException) {
                    val code = when (e) {
                        is GetCredentialCancellationException -> "cancel"
                        is NoCredentialException -> "none"
                        else -> "passkey"
                    }
                    result.error(code, "${e.type} ${e.errorMessage ?: ""}", null)
                }
            })
    }
}

class StoryProvider : ContentProvider() {
    private fun file(uri: Uri): File? {
        val dir = context?.cacheDir ?: return null
        val f = File(dir, File(uri.lastPathSegment ?: return null).name)
        return if (f.isFile && f.canonicalPath.startsWith(dir.canonicalPath)) f else null
    }

    override fun onCreate() = true
    override fun getType(uri: Uri) = "image/png"
    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor? =
        file(uri)?.let { ParcelFileDescriptor.open(it, ParcelFileDescriptor.MODE_READ_ONLY) }

    override fun query(uri: Uri, projection: Array<out String>?, selection: String?,
                       selectionArgs: Array<out String>?, sortOrder: String?): Cursor? {
        val f = file(uri) ?: return null
        return MatrixCursor(arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)).apply {
            addRow(arrayOf<Any>(f.name, f.length()))
        }
    }

    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?) = 0
    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<out String>?) = 0
}
KT

# 6. flutter_local_notifications 需要 core library desugaring
python3 - android/app/build.gradle.kts <<'PY'
import re
import sys
path = sys.argv[1]
g = open(path, encoding="utf-8").read()
if "isCoreLibraryDesugaringEnabled" not in g:
    g = g.replace("compileOptions {", "compileOptions {\n        isCoreLibraryDesugaringEnabled = true", 1)
if "desugar_jdk_libs" not in g:
    g += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
# 官網截圖用的展示版：編譯時帶 -Pdemo 就換成另一個套件 ID，資料和平常安裝的 App 分開
if 'hasProperty("demo")' not in g:
    g = g.replace("defaultConfig {", 'defaultConfig {\n        if (project.hasProperty("demo")) applicationIdSuffix = ".demo"', 1)
open(path, "w", encoding="utf-8").write(g)
print("build.gradle.kts 已更新")
PY

# 7. App 圖示：tool/icon/ 由 tool/make_android_icon.swift 從 tool/icon_source/ 產生
for dir in tool/icon/mipmap-*; do
  mkdir -p "android/app/src/main/res/$(basename "$dir")"
  cp "$dir"/* "android/app/src/main/res/$(basename "$dir")/"
done
# 通知圖示只在程式裡用名字引用，要告訴打包工具別把它當沒用到的資源刪掉
mkdir -p android/app/src/main/res/raw
cat > android/app/src/main/res/raw/keep.xml <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<resources xmlns:tools="http://schemas.android.com/tools" tools:keep="@mipmap/ic_notification" />
XML
echo "App 圖示已更新"

# 8. 課文書架：單字表要用中文辨識器，模型要另外加；日文、韓文、印地文辨識器沒用到，告訴 R8 不用找
python3 - android/app/build.gradle.kts <<'PY'
import sys
path = sys.argv[1]
g = open(path, encoding="utf-8").read()
if "text-recognition-chinese" not in g:
    g += '\ndependencies {\n    implementation("com.google.mlkit:text-recognition-chinese:16.0.1")\n}\n'
open(path, "w", encoding="utf-8").write(g)
print("build.gradle.kts 已加中文辨識")
PY
cat > android/app/proguard-rules.pro <<'TXT'
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
# release 版 R8 會縮減掉 ML Kit 用反射找的類別，辨識時 NullPointerException（getClass() on a null object）→ 全部保留
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_text_common.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_common.** { *; }
-keep class com.google_mlkit_text_recognition.** { *; }
-keep class com.google_mlkit_document_scanner.** { *; }
# 通行密鑰：Credential Manager 用反射找 Play services 的實作
-if class androidx.credentials.CredentialManager
-keep class androidx.credentials.playservices.** { *; }
TXT

# 通行密鑰用 Credential Manager；play-services-auth 讓 Android 13 以下也能用
python3 - android/app/build.gradle.kts <<'PY'
import sys
path = sys.argv[1]
g = open(path, encoding="utf-8").read()
if "androidx.credentials:credentials:" not in g:
    g += '''
dependencies {
    implementation("androidx.credentials:credentials:1.5.0")
    implementation("androidx.credentials:credentials-play-services-auth:1.5.0")
}
'''
open(path, "w", encoding="utf-8").write(g)
print("build.gradle.kts 已加 Credential Manager")
PY

# 9. 發版金鑰：release 用自己的金鑰（~/.juango/key.properties，由 tools/建立發版金鑰.sh 建立），不用 debug.keystore。
#    沒有金鑰時：-Pdemo（官網截圖展示版）、-PdebugSigning=true（只測編譯）或 CI（GitHub 只檢查編譯）照舊用 debug 金鑰；
#    其他 release 建置（裝到手機、發內測版）直接失敗，免得又發出 debug 金鑰簽的 APK。
python3 - android/app/build.gradle.kts <<'PY'
import sys
path = sys.argv[1]
g = open(path, encoding="utf-8").read()
if "releaseKey" not in g:
    head = '''// 發版金鑰（tool/產生Android專案.sh 第 9 段加的）：路徑可用 JUANGO_KEY_PROPERTIES 換
val releaseKeyFile = file(System.getenv("JUANGO_KEY_PROPERTIES") ?: "${System.getProperty("user.home")}/.juango/key.properties")
val releaseKey: Map<String, String> = if (!releaseKeyFile.exists()) emptyMap() else releaseKeyFile.readLines()
    .filter { "=" in it && !it.trimStart().startsWith("#") }
    .associate { it.substringBefore("=").trim() to it.substringAfter("=").trim() }
val allowDebugSigning = project.hasProperty("demo") || project.hasProperty("debugSigning") || System.getenv("CI") != null

android {'''
    assert g.count("\nandroid {") == 1, "找不到 android {"
    g = g.replace("\nandroid {", "\n" + head, 1)
    old = '''            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")'''
    assert old in g, "找不到預設的 release signingConfig"
    g = g.replace(old, '''            signingConfig = signingConfigs.getByName(if (releaseKey.isEmpty()) "debug" else "release")''', 1)
    g = g.replace("    buildTypes {", '''    signingConfigs {
        if (!releaseKey.isEmpty()) create("release") {
            storeFile = file(releaseKey.getValue("storeFile"))
            storePassword = releaseKey.getValue("storePassword")
            keyAlias = releaseKey.getValue("keyAlias")
            keyPassword = releaseKey.getValue("keyPassword")
        }
    }

    buildTypes {''', 1)
    g += '''
// 沒有發版金鑰又不是展示版／測編譯／CI：不准做出 debug 金鑰簽的 release APK
tasks.matching { it.name == "assembleRelease" || it.name == "bundleRelease" }.configureEach {
    doFirst {
        if (releaseKey.isEmpty() && !allowDebugSigning) throw GradleException(
            "找不到發版金鑰 ${releaseKeyFile.path}：先在終端機跑 bash tools/建立發版金鑰.sh（只測編譯可加 -PdebugSigning=true）")
    }
}
'''
open(path, "w", encoding="utf-8").write(g)
print("build.gradle.kts 已設定發版金鑰")
PY

# 10. 只打包 arm64（DC-DEDC2854）：現在的 Android 手機和 Mac 上的 BlueStacks 都是 arm64。
#     --target-platform 只管 Flutter 自己的 .so，ML Kit 文字辨識的 x86_64、armeabi-v7a 版要靠 packaging 排除。
#     全部 ABI 都要（x86_64 模擬器、32 位元舊手機）時帶 -PallAbis=true。95 MB → 約 36 MB。
python3 - android/app/build.gradle.kts <<'PY'
import re
import sys
path = sys.argv[1]
g = open(path, encoding="utf-8").read()
block = '''    // 只打包 arm64（tool/產生Android專案.sh 第 10 段）：要全部 ABI 帶 -PallAbis=true
    if (!project.hasProperty("allAbis")) {
        packaging {
            jniLibs {
                excludes += listOf("lib/x86_64/**", "lib/x86/**", "lib/armeabi-v7a/**")
            }
        }
    }

'''
if 'hasProperty("allAbis")' not in g:
    # 舊版只在 -Parm64only 時排除，先拿掉
    g = re.sub(r'    if \(project\.hasProperty\("arm64only"\)\) \{.*?\n    \}\n\n', '', g, count=1, flags=re.S)
    anchor = "    signingConfigs {" if "    signingConfigs {" in g else "    buildTypes {"
    assert anchor in g, "找不到 signingConfigs／buildTypes"
    g = g.replace(anchor, block + anchor, 1)
open(path, "w", encoding="utf-8").write(g)
print("build.gradle.kts 已設定只打包 arm64")
PY

# 11. 推播公告（lib/push.dart）：把 Firebase 主控台下載的 google-services.json 放在 android/ 資料夾（不進 git），
#     編譯時照套件名稱寫進 App。沒有這個檔也能編譯，只是 App 裡沒有公告通知。
python3 - android/app/build.gradle.kts android/app/src/main/AndroidManifest.xml <<'PY'
import sys
path, manifest = sys.argv[1:]
g = open(path, encoding="utf-8").read()
if "google-services.json" not in g:
    g += '''
// 推播（tool/產生Android專案.sh 第 11 段）：和 google-services 外掛寫進去的值相同，但沒有設定檔時不會讓編譯失敗
val firebaseFile = rootProject.file("../google-services.json")
if (firebaseFile.exists()) {
    @Suppress("UNCHECKED_CAST")
    val json = groovy.json.JsonSlurper().parse(firebaseFile) as Map<String, Any>
    val info = json["project_info"] as Map<*, *>
    val clients = (json["client"] as List<*>).map { it as Map<*, *> }
    fun appOf(c: Map<*, *>) = c["client_info"] as Map<*, *>
    val id = "me.howweichi.juango" + (if (project.hasProperty("demo")) ".demo" else if (project.hasProperty("dev")) ".dev" else "")
    val client = clients.firstOrNull { (appOf(it)["android_client_info"] as Map<*, *>)["package_name"] == id }
    if (client == null) logger.warn("google-services.json 裡沒有 $id，這份 App 不會有推播")
    else android {
        buildFeatures { resValues = true }
        defaultConfig {
            resValue("string", "google_app_id", appOf(client)["mobilesdk_app_id"] as String)
            resValue("string", "gcm_defaultSenderId", info["project_number"] as String)
            resValue("string", "project_id", info["project_id"] as String)
            resValue("string", "google_api_key", ((client["api_key"] as List<*>).first() as Map<*, *>)["current_key"] as String)
        }
    }
}
'''
open(path, "w", encoding="utf-8").write(g)
m = open(manifest, encoding="utf-8").read()
# 使用者同意收公告之前不要產生裝置代碼，也不收集使用數據
for name, attr in [
    ("firebase_messaging_auto_init_enabled", 'android:value="false"'),
    ("firebase_analytics_collection_enabled", 'android:value="false"'),
    ("com.google.firebase.messaging.default_notification_icon", 'android:resource="@mipmap/ic_notification"'),
    ("com.google.firebase.messaging.default_notification_channel_id", 'android:value="announcements"'),
]:
    if name not in m:
        m = m.replace("</application>", f'        <meta-data android:name="{name}" {attr} />\n    </application>', 1)
open(manifest, "w", encoding="utf-8").write(m)
print("推播設定已更新")
PY

# 12. Dev 版（-Pdev=true）：和 iOS 的 tools/裝開發版到手機.sh 一樣，套件 .dev、名稱「捲字 Dev」、Dev 圖示，不蓋正式版
python3 - android/app/build.gradle.kts android/app/src/main/AndroidManifest.xml <<'PY'
import re
import sys
path, manifest = sys.argv[1:]
g = open(path, encoding="utf-8").read()
if "val isDev" not in g:
    g = g.replace("val allowDebugSigning = project.hasProperty(\"demo\") || ", '''// dev：和 iOS 的 tools/裝開發版到手機.sh 一樣，套件 .dev、名稱「捲字 Dev」、Dev 圖示，不蓋正式版
val isDev = project.hasProperty("dev")
val allowDebugSigning = project.hasProperty("demo") || isDev || ''', 1)
    demo = '        if (project.hasProperty("demo")) applicationIdSuffix = ".demo"\n'
    assert demo in g and "val isDev" in g, "找不到 demo 設定"
    g = g.replace(demo, demo + '''        if (isDev) applicationIdSuffix = ".dev"
        manifestPlaceholders["appLabel"] = if (isDev) "捲字 Dev" else "@string/app_name"
        manifestPlaceholders["launcherIcon"] = if (isDev) "@mipmap/ic_launcher_dev" else "@mipmap/ic_launcher"
''', 1)
open(path, "w", encoding="utf-8").write(g)
m = open(manifest, encoding="utf-8").read()
m = re.sub(r'android:label="[^"]*"', 'android:label="${appLabel}"', m, count=1)
m = re.sub(r'android:icon="[^"]*"', 'android:icon="${launcherIcon}"', m, count=1)
open(manifest, "w", encoding="utf-8").write(m)
print("Dev 版設定已更新")
PY
