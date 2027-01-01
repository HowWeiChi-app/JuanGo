// 帳號與同步：Email 登入連結、把單字和進度備份到雲端。
// 和 iOS 版共用同一個 Supabase 專案和同一份備份格式，同一個帳號在兩邊的資料會合併。

import 'dart:async';
import 'dart:convert';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'badges.dart' as art;
import 'clock.dart';
import 'dev_log.dart';
import 'models.dart';
import 'settings.dart';
import 'store.dart';
import 'textbook.dart';
import 'word_report.dart' show userAgent;

/// 這把 key 本來就要放在 App 裡，能碰到什麼由 supabase/01_基礎資料表.sql 的資料列權限決定
class CloudConfig {
  static const url = 'https://zqvxfundqjegjveifqus.supabase.co';
  static const key = 'sb_publishable_gUOXTGlBLJQPrfEE1edEag_NAo5mI68';
}

/// 系統的通行密鑰視窗（tool/產生Android專案.sh 寫的 MainActivity.kt，用 Credential Manager）。
/// method 是 create 或 get，進出都是 WebAuthn 的 JSON；使用者關掉視窗時回 null
typedef PasskeyPrompt = Future<String?> Function(String method, String options);

Future<String?> _systemPasskey(String method, String options) async {
  try {
    return await const MethodChannel('juango/passkey')
        .invokeMethod<String>(method, options);
  } on PlatformException catch (e) {
    if (e.code == 'cancel') return null;
    DevLog.add('cloud', '通行密鑰：${e.code} ${e.message ?? ''}');
    if (e.code == 'exists') throw const CloudFailure('這台裝置的通行密鑰已經加過了');
    if (e.code == 'none') {
      throw const CloudFailure('這台裝置沒有可用的通行密鑰，請改用 Email 登入');
    }
    throw const CloudFailure('無法使用通行密鑰。請確認手機已設定螢幕鎖定和密碼管理工具。');
  }
}

/// 給使用者看的錯誤文字：去掉後面的 HTTP 狀態碼
String serverMessage(Object e) => '$e'.replaceFirst(RegExp(r'（\d+）$'), '');

class CloudFailure implements Exception {
  const CloudFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

class CloudSession {
  CloudSession({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.userId,
    required this.email,
  });

  factory CloudSession.fromJson(Map<String, dynamic> j) => CloudSession(
    accessToken: j['accessToken'] as String,
    refreshToken: j['refreshToken'] as String,
    expiresAt: DateTime.parse(j['expiresAt'] as String),
    userId: j['userId'] as String,
    email: j['email'] as String? ?? '',
  );

  String accessToken, refreshToken;
  DateTime expiresAt;
  final String userId, email;

  Map<String, dynamic> toJson() => {
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'expiresAt': expiresAt.toUtc().toIso8601String(),
    'userId': userId,
    'email': email,
  };
}

/// 登入資料放的地方；App 用系統加密儲存，測試換成記憶體
abstract class CloudVault {
  Future<String?> read();
  Future<void> write(String? value);
}

class _SecureVault implements CloudVault {
  static const _storage = FlutterSecureStorage();
  static const _key = 'cloud.session';
  @override
  Future<String?> read() => _storage.read(key: _key);
  @override
  Future<void> write(String? value) => value == null
      ? _storage.delete(key: _key)
      : _storage.write(key: _key, value: value);
}

class Cloud extends ChangeNotifier {
  Cloud._(this._client, this._vault);
  static Cloud shared = Cloud._(http.Client(), _SecureVault());

  /// 好友和房間的連結（juango://friend/…、juango://room/…）交給畫面處理；畫面還沒準備好就先記著
  static void Function(Uri)? onShareLink;
  static Uri? pendingShareLink;

  @visibleForTesting
  static void resetForTest(http.Client client, CloudVault vault) =>
      shared = Cloud._(client, vault);

  static const _lastSyncKey = 'cloud.lastSync';
  static const _stampKey = 'cloud.stamp';

  final http.Client _client;
  final CloudVault _vault;
  StreamSubscription<Uri>? _links;
  Future<String>? _refreshing;
  String? _lastLink;

  CloudSession? session;
  DateTime? lastSync;
  bool syncing = false;

  /// 這支手機這次登入後最後一次寫上雲端的備份時間（updated_at）。進背景的上傳只蓋這一份：
  /// 還沒成功同步過、或別台裝置後來傳過，就不蓋，等下次同步合併
  String? _stamp;
  Future<String>? _syncTask;
  bool _signingOut = false;

  /// 登入連結回來時要告訴使用者的話
  String? notice;

  bool get signedIn => session != null;

  // MARK: 活動徽章

  static const _badgesKey = 'cloud.events', _celebratedKey = 'cloud.celebrated';

  /// 這個帳號拿到的活動徽章，和開跑了、還沒拿到的（沒登入也看得到）：伺服器判斷誰拿得到（supabase/59_活動徽章.sql）。
  /// 整份存在手機上，離線也看得到；換帳號就不算。[_badgeOwner] 沒登入是空字串
  String? _badgeOwner;
  List<BadgeKind> _badges = const [];

  /// 這支手機播過慶祝動畫的（[badgeKey]）。伺服器也記一份，重裝或換手機才不會再播
  List<String> _celebrated = const [];

  List<BadgeKind> get eventBadges => _badgeOwner == (session?.userId ?? '')
      ? _badges
      // 剛換帳號、還沒問到時，只留沒拿到的：別人拿到的不能帶過來
      : [..._badges.where((k) => !k.got)];

  /// 帳號|徽章|第幾次
  String badgeKey(BadgeKind k) => '$_badgeOwner|${k.id}|${k.party?.rev ?? ''}';

  /// 剛拿到、還沒慶祝的
  BadgeKind? get freshBadge => eventBadges
      .where(
        (k) => k.got && k.party != null && !_celebrated.contains(badgeKey(k)),
      )
      .firstOrNull;

  /// 每次同步完、登出、沒登入的人回到 App 時問一次；伺服器還沒開通或沒網路就下次再說
  Future<void> refreshBadges() async {
    final user = session?.userId ?? '';
    try {
      final got = await rpc(
        'my_badges',
        const {},
        const Duration(seconds: 10),
        user.isNotEmpty,
      );
      if (got is! List || (session?.userId ?? '') != user) return;
      _badgeOwner = user;
      _badges = art.eventBadges(got);
      notifyListeners();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_badgesKey, [user, jsonEncode(got)]);
      // 播過了伺服器還不知道（那時沒網路）：再報一次
      for (final k in _badges) {
        if (k.got && _celebrated.contains(badgeKey(k))) await _reportPlayed(k);
      }
    } catch (e) {
      debugPrint('活動徽章拿不到：$e');
    }
  }

  /// 草稿（後台按「先發給自己」）可以一直重看，不用記
  Future<void> _reportPlayed(BadgeKind k) async {
    if (k.party?.rev != 'live') return;
    try {
      await rpc('badge_played', {'p_id': k.id}, const Duration(seconds: 10));
    } catch (e) {
      debugPrint('慶祝紀錄回報失敗，下次再報：$e');
    }
  }

  Future<void> badgeCelebrated(BadgeKind k) async {
    _celebrated = [..._celebrated, badgeKey(k)];
    unawaited(_reportPlayed(k));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_celebratedKey, _celebrated);
    } catch (e) {
      debugPrint('慶祝紀錄儲存失敗：$e');
    }
  }

  /// 伺服器上的帳號資訊（supabase/02_帳號資訊.sql 的 my_account）：
  /// id（10 碼使用者 ID）、tester（開發帳號）、placed_level（程度測驗）、plan／expires_at（Pro）。登出後是 null
  Map<String, dynamic>? account;

  /// 使用者 ID（好友代碼），設定頁顯示
  String? get accountId => account?['id'] as String?;

  /// 向伺服器拿帳號資訊。做過程度測驗的帳號，換手機或重裝後不用重測
  Future<void> loadAccount() async {
    if (!signedIn) return;
    try {
      final j = await rpc('my_account', const {}, const Duration(seconds: 10));
      if (j is! Map<String, dynamic> || !signedIn) return;
      account = j;
      final placed = (j['placed_level'] as num?)?.toInt();
      final s = AppSettings.shared;
      if (placed != null && !s.levelTested) {
        s.update((x) {
          x.levelTested = true;
          x.level = '$placed';
        });
      }
      notifyListeners();
    } catch (e) {
      debugPrint('帳號資訊拿不到：$e');
    }
  }

  /// 讀不出登入資料（例如換手機還原）就當作沒登入，不影響 App 其他功能
  Future<void> load() async {
    try {
      final saved = await _vault.read();
      if (saved != null) {
        session = CloudSession.fromJson(
          jsonDecode(saved) as Map<String, dynamic>,
        );
      }
      final prefs = await SharedPreferences.getInstance();
      final last = prefs.getString(_lastSyncKey);
      lastSync = last == null ? null : DateTime.tryParse(last)?.toLocal();
      _stamp = prefs.getString(_stampKey);
      if (prefs.getStringList(_badgesKey) case [final user, final json]) {
        _badges = art.eventBadges(jsonDecode(json) as List);
        _badgeOwner = user;
      }
      _celebrated = prefs.getStringList(_celebratedKey) ?? const [];
    } catch (e) {
      debugPrint('登入資料讀取失敗：$e');
      session = null;
    }
  }

  /// 開始接收登入連結。App 是被連結打開時，第一筆就是那個連結
  void listenForLinks() {
    if (_links != null) return;
    try {
      _links = AppLinks().uriLinkStream.listen(
        open,
        onError: (Object e) => debugPrint('登入連結讀取失敗：$e'),
      );
    } catch (e) {
      debugPrint('登入連結無法使用：$e');
    }
  }

  // MARK: 登入

  /// App Store／Google Play 審核人員用的帳號：不寄信，輸入的 6 位數是 Supabase 裡設的密碼
  /// （App 裡不存）。一般權限
  static const reviewEmail = 'appreview@howweichi.me';

  /// 寄 6 位數驗證碼到 Email（Supabase 信件範本顯示 {{ .Token }}）。
  /// 驗證碼在哪台裝置看信都能用，不用像連結一樣跳回 App
  Future<void> sendCode(String email) async {
    if (email.trim().toLowerCase() == reviewEmail) return;
    try {
      await _send(
        Uri.parse('${CloudConfig.url}/auth/v1/otp'),
        'POST',
        json: {'email': email.trim().toLowerCase(), 'create_user': true},
        auth: false,
      );
    } on _HttpFailure catch (e) {
      // 伺服器寄不出信，原文是英文（Error sending confirmation email）
      if (e.status < 500) rethrow;
      throw _HttpFailure(e.status, '驗證碼暫時無法寄出，請過幾分鐘再試');
    }
  }

  /// 用信裡的驗證碼登入，登入後同步一次，回傳要顯示的話
  Future<String> verify(String email, String code) async {
    final address = email.trim().toLowerCase();
    final digits = code.replaceAll(RegExp(r'\D'), '');
    final review = address == reviewEmail;
    final String body;
    try {
      body = await _send(
        Uri.parse(
          '${CloudConfig.url}/auth/v1/${review ? 'token?grant_type=password' : 'verify'}',
        ),
        'POST',
        json: review
            ? {'email': address, 'password': digits}
            : {'type': 'email', 'email': address, 'token': digits},
        auth: false,
      );
    } on _HttpFailure catch (e) {
      if (e.status == 400 || e.status == 401 || e.status == 403) {
        throw const CloudFailure('驗證碼錯誤或已過期，請重新寄送');
      }
      rethrow;
    }
    return _adopt(body, email.trim());
  }

  /// 存下登入回應裡的 session，同步一次，回傳要顯示的話
  Future<String> _adopt(String body, String email) async {
    final j = jsonDecode(body);
    final access = j is Map ? j['access_token'] : null;
    final refresh = j is Map ? j['refresh_token'] : null;
    Map<String, dynamic>? claims;
    if (access is String) claims = _claims(access);
    final sub = claims == null ? null : claims['sub'];
    if (access is! String || refresh is! String || sub is! String) {
      throw const CloudFailure('登入失敗：無法辨識登入資料');
    }
    _store(
      CloudSession(
        accessToken: access,
        refreshToken: refresh,
        expiresAt: _expiry(j['expires_in'] as num? ?? 3600),
        userId: sub,
        email: claims?['email'] as String? ?? email,
      ),
    );
    notifyListeners();
    // 和 iOS 的「輸入驗證碼」一樣：同步成功才說已完成同步，失敗就只說已登入（之後會自動再同步）
    final signed = session?.email ?? '';
    try {
      await sync();
      return '已登入 $signed，已完成同步';
    } catch (_) {
      return '已登入 $signed';
    }
  }

  // MARK: 通行密鑰

  PasskeyPrompt passkeyPrompt = _systemPasskey;

  /// Supabase 開了通行密鑰才顯示按鈕
  bool passkeysEnabled = false;

  Future<void> loadPasskeysEnabled() async {
    try {
      final j = jsonDecode(
        await _send(
          _authUrl('settings'),
          'GET',
          auth: false,
          timeout: const Duration(seconds: 10),
        ),
      );
      final on = j is Map && j['passkeys_enabled'] == true;
      if (on == passkeysEnabled) return;
      passkeysEnabled = on;
      notifyListeners();
    } catch (e) {
      debugPrint('通行密鑰設定拿不到：$e');
    }
  }

  /// 用通行密鑰登入，回傳要顯示的話；使用者取消回 null
  Future<String?> signInWithPasskey() async {
    final body = await _passkeyCeremony('authentication', 'get', auth: false);
    return body == null ? null : _adopt(body, '');
  }

  /// 幫目前的帳號新增通行密鑰；使用者取消回 false
  Future<bool> addPasskey() async =>
      await _passkeyCeremony('registration', 'create', auth: true) != null;

  /// 兩種 WebAuthn 流程都是：跟伺服器拿 challenge、手機簽名、送回去驗證
  Future<String?> _passkeyCeremony(
    String kind,
    String method, {
    required bool auth,
  }) async {
    final j = jsonDecode(
      await _send(
        _authUrl('passkeys/$kind/options'),
        'POST',
        json: {},
        auth: auth,
      ),
    );
    final id = j is Map ? j['challenge_id'] : null;
    final options = j is Map ? j['options'] : null;
    if (id is! String || options is! Map) {
      throw const CloudFailure('看不懂伺服器的回應');
    }
    final answer = await passkeyPrompt(method, jsonEncode(options));
    if (answer == null) return null;
    return _send(
      _authUrl('passkeys/$kind/verify'),
      'POST',
      json: {'challenge_id': id, 'credential': jsonDecode(answer)},
      auth: auth,
    );
  }

  Future<List<Passkey>> passkeys() async {
    final j = jsonDecode(await _send(_authUrl('passkeys'), 'GET')) as List;
    return [
      for (final k in j.cast<Map<String, dynamic>>())
        Passkey(
          k['id'] as String,
          (k['friendly_name'] as String?) ?? '',
          DateTime.tryParse(k['created_at'] as String? ?? '')?.toLocal(),
        ),
    ];
  }

  Future<void> deletePasskey(String id) async {
    await _send(_authUrl('passkeys/$id'), 'DELETE');
  }

  static const _passkeyAskedKey = 'cloud.passkeyAsked';

  /// 提醒這個帳號新增通行密鑰時的說明；null 就是不用問。每個帳號在這支手機問一次：
  /// 完全沒有，或只在 iPhone 加過的人才問，連不上就下次再說
  Future<String?> passkeyOffer() async {
    final id = session?.userId;
    if (id == null) return null;
    final prefs = await SharedPreferences.getInstance();
    if ((prefs.getStringList(_passkeyAskedKey) ?? []).contains(id)) return null;
    await loadPasskeysEnabled();
    if (!passkeysEnabled || session?.userId != id) return null;
    try {
      final keys = await passkeys();
      if (session?.userId != id || !keys.every((k) => k.onOtherSystem)) {
        return null;
      }
      return '${keys.isEmpty ? '' : '這個帳號在 iPhone 加過通行密鑰，這支手機要另外新增一個。'}'
          '下次可用指紋、臉部或螢幕鎖定登入，不用收驗證碼。之後也可在「設定 › 帳號」新增。';
    } catch (_) {
      return null;
    }
  }

  Future<void> passkeyAsked() async {
    final id = session?.userId;
    if (id == null) return;
    final prefs = await SharedPreferences.getInstance();
    final old = prefs.getStringList(_passkeyAskedKey) ?? [];
    if (!old.contains(id)) {
      await prefs.setStringList(_passkeyAskedKey, [...old, id]);
    }
  }

  Uri _authUrl(String path) => Uri.parse('${CloudConfig.url}/auth/v1/$path');

  static String? _passkeyMessage(Object? code) => switch (code) {
    'passkey_disabled' => '通行密鑰尚未開放',
    'too_many_passkeys' => '通行密鑰數量已達上限，請先刪除不用的',
    'webauthn_credential_exists' => '這把通行密鑰已經加過了',
    'webauthn_challenge_expired' ||
    'webauthn_challenge_not_found' => '操作逾時，請再試一次',
    'webauthn_credential_not_found' ||
    'webauthn_verification_failed' => '通行密鑰驗證失敗，請再試一次或改用 Email 登入',
    _ => null,
  };

  /// 收到 juango://login-callback：登入成功就同步一次
  Future<void> open(Uri uri) async {
    final raw = uri.toString();
    if (raw == _lastLink) return; // 畫面重建時系統可能再給一次同一個連結
    _lastLink = raw;
    if (uri.scheme == 'juango' &&
        (uri.host == 'friend' || uri.host == 'room' || uri.host == 'group')) {
      final h = onShareLink;
      if (h != null) {
        h(uri);
      } else {
        pendingShareLink = uri;
      }
      return;
    }
    if (!handle(uri)) {
      notifyListeners();
      return;
    }
    // 只設一次 notice（iOS 的 RootView 也是先「已登入」再同步；同步成功才改成「已完成同步」），免得跳出兩個視窗
    final email = session?.email ?? '';
    try {
      await sync();
      notice = '已登入 $email，已完成同步';
    } catch (_) {
      notice = '已登入 $email';
    }
    notifyListeners();
  }

  /// juango://login-callback#access_token=…&refresh_token=…&expires_in=…（或 #error=…）。
  /// 這個連結讓使用者完成登入時回傳 true
  bool handle(Uri uri) {
    if (uri.scheme != 'juango') return false;
    final Map<String, String> p;
    try {
      p = Uri.splitQueryString(
        uri.fragment.isNotEmpty ? uri.fragment : uri.query,
      );
    } catch (_) {
      notice = '登入失敗：無法辨識登入資料';
      return false;
    }
    final error = p['error_description'] ?? p['error'];
    if (error != null) {
      notice = error.contains('expired') ? '登入連結已過期，請重新寄送' : '登入失敗：$error';
      return false;
    }
    final access = p['access_token'], refresh = p['refresh_token'];
    if (access == null || refresh == null) return false;
    final claims = _claims(access);
    final sub = claims?['sub'];
    if (sub is! String) {
      notice = '登入失敗：無法辨識登入資料';
      return false;
    }
    _store(
      CloudSession(
        accessToken: access,
        refreshToken: refresh,
        expiresAt: _expiry(num.tryParse(p['expires_in'] ?? '') ?? 3600),
        userId: sub,
        email: claims?['email'] as String? ?? '',
      ),
    );
    return true;
  }

  /// 登出：先把單字、進度和設定傳上雲端，再從這支手機移除（下次登入會拿回來）。
  /// 上傳失敗就不登出，免得沒傳上去的東西不見
  Future<void> signOut() async {
    // 之後不會再有別的同步：清掉資料後才跑的話，單字又會回到這支手機
    _signingOut = true;
    try {
      if (signedIn) {
        // 正在跑的同步讀到的可能是舊資料：等它結束（成不成功都算），再同步一次
        await _syncTask?.then<void>((_) {}, onError: (_) {});
        await _runSync();
        // 課文書架也要先上傳，失敗就不登出（和單字一樣）
        if (!await Shelf.shared.syncForSignOut()) {
          throw const CloudFailure('尚未登出：課文書架尚未上傳至雲端。請連接網路後再試一次。');
        }
      }
      AppStore.shared.wipeAccount();
      AppSettings.shared.resetAccount();
      await Shelf.shared.reset();
      await _endSession();
    } finally {
      _signingOut = false;
    }
  }

  Future<void> _endSession() async {
    final token = session?.accessToken;
    _store(null);
    account = null;
    final forgotten = _forgetSync();
    notifyListeners();
    try {
      await forgotten;
      if (token != null) {
        await _client
            .post(
              Uri.parse('${CloudConfig.url}/auth/v1/logout'),
              headers: {
                'apikey': CloudConfig.key,
                'Authorization': 'Bearer $token',
              },
            )
            .timeout(const Duration(seconds: 10));
      }
    } catch (e) {
      debugPrint('登出時連不上伺服器：$e');
    }
  }

  /// 刪除帳號和雲端上的所有資料；這台裝置上的單字會保留
  Future<void> deleteAccount() async {
    await _send(
      _rest('rpc/delete_my_app_data'),
      'POST',
      json: {'p_app': 'juango'},
    );
    _store(null);
    account = null;
    AppStore.shared.clearRecords();
    final forgotten = _forgetSync();
    notifyListeners();
    await forgotten;
  }

  static DateTime _expiry(num seconds) =>
      DateTime.now().add(Duration(seconds: seconds.toInt() - 60));

  void _store(CloudSession? s) {
    final signingIn = s != null && session == null;
    if ((s == null) != (session == null)) {
      DevLog.add('cloud', s == null ? '登出' : '登入');
    }
    // 新的登入（不是更新 token）就算是過期後重新登入，也要先同步過才能在背景上傳
    if (s != null && s.userId != session?.userId) {
      final switched = session != null;
      if (AppStore.shared.attachRecords(s.userId) || switched) lastSync = null;
      _stamp = null;
      unawaited(_saveSync());
    }
    final account = session?.userId;
    session = s;
    if (s == null && account != null) {
      unawaited(refreshBadges()); // 登入的話同步完會問
    }
    unawaited(_persist(s));
    if (signingIn) unawaited(loadAccount());
  }

  Future<void> _persist(CloudSession? s) async {
    try {
      await _vault.write(s == null ? null : jsonEncode(s.toJson()));
    } catch (e) {
      debugPrint('登入資料儲存失敗：$e');
    }
  }

  static Map<String, dynamic>? _claims(String jwt) {
    final parts = jwt.split('.');
    if (parts.length < 2) return null;
    try {
      return jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      ) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<String> _accessToken() {
    final s = session;
    if (s == null) throw const CloudFailure('請先登入');
    if (s.expiresAt.isAfter(DateTime.now())) return Future.value(s.accessToken);
    // refresh token 只能用一次，同時有兩個請求時要共用同一次更新
    return _refreshing ??= _refresh(s).whenComplete(() => _refreshing = null);
  }

  Future<String> _refresh(CloudSession s) async {
    Future<String> request() => _send(
      Uri.parse('${CloudConfig.url}/auth/v1/token')
          .replace(queryParameters: {'grant_type': 'refresh_token'}),
      'POST',
      json: {'refresh_token': s.refreshToken},
      auth: false,
    );
    try {
      final String body;
      try {
        body = await request();
      } on _HttpFailure {
        rethrow;
      } on CloudFailure {
        // 沒收到回覆：伺服器幾秒內還接受同一個 token，馬上再問一次才拿得到新的
        return await _finishRefresh(s, await request());
      }
      return await _finishRefresh(s, body);
    } on _HttpFailure catch (e) {
      if (e.status == 400 || e.status == 401) {
        if (identical(session, s)) _store(null);
        notifyListeners();
        throw const CloudFailure('登入已過期，請重新登入');
      }
      rethrow;
    }
  }

  Future<String> _finishRefresh(CloudSession s, String body) async {
    final j = jsonDecode(body) as Map<String, dynamic>;
    final access = j['access_token'], refresh = j['refresh_token'];
    if (access is! String || refresh is! String) {
      throw const CloudFailure('登入資料更新失敗');
    }
    s
      ..accessToken = access
      ..refreshToken = refresh
      ..expiresAt = _expiry(j['expires_in'] as num? ?? 3600);
    // 舊 token 已經失效，新的存好才算完成
    if (identical(session, s)) await _persist(s);
    return access;
  }

  // MARK: 同步

  /// 先把雲端備份合併進這台裝置（只刪在別處刪掉的），再把合併後的結果傳回去。已經在同步就等那一次
  Future<String> sync() async {
    if (!signedIn || _signingOut) return '';
    return _runSync();
  }

  Future<String> _runSync() => _syncTask ??= _mergeAndUpload().whenComplete(() {
    _syncTask = null;
    syncing = false;
    notifyListeners();
    // 成不成功都問一次：剛上傳的練習紀錄、對戰都可能讓人拿到活動徽章
    unawaited(refreshBadges());
  });

  Future<String> _mergeAndUpload() async {
    final owner = session?.userId;
    if (owner == null) throw const CloudFailure('請先登入');
    syncing = true;
    notifyListeners();
    var result = '已上傳';
    final remote = await _download();
    if (remote != null) {
      // 等的時候登出或換了帳號：這份備份不能再放進手機
      _stillSignedIn(owner);
      // 登入後第一次同步：連設定一起拿回來（登出時這支手機的設定已經清掉）
      final merged = AppStore.shared.restore(
        remote,
        settings: lastSync == null,
        sync: true,
      );
      result = '已同步（$merged）';
    }
    _stillSignedIn(owner);
    final stamp = _newStamp();
    await _upload(owner, stamp);
    _stillSignedIn(owner);
    AppStore.shared.claimRecords(owner);
    await _markSynced(stamp);
    return result;
  }

  void _stillSignedIn(String owner) {
    if (session?.userId != owner) {
      throw const CloudFailure('登入狀態已變更，本次未同步');
    }
  }

  /// 回到 App 時的自動同步，失敗了下次再試，不打擾使用者
  Future<void> syncQuietly() async {
    if (!signedIn) return refreshBadges(); // 登入的人同步完會問
    unawaited(loadAccount());
    try {
      await sync();
    } catch (e) {
      debugPrint('同步失敗：$e');
    }
  }

  /// App 進背景時把最新資料傳上去，只蓋這支手機上次寫的那一份（見 [_stamp]）。
  /// token 過期就等下次打開，免得更新到一半被系統暫停
  Future<void> backgroundPush() async {
    final s = session, seen = _stamp;
    if (s == null ||
        seen == null ||
        syncing ||
        _signingOut ||
        !s.expiresAt.isAfter(DateTime.now())) {
      return;
    }
    try {
      final stamp = _newStamp();
      final rows = jsonDecode(
        await _send(
          _rest('juango_user_backups', {
            'user_id': 'eq.${s.userId}',
            'updated_at': 'eq.$seen',
            'select': 'user_id',
          }),
          'PATCH',
          json: {'data': AppStore.shared.fullBackup(), 'updated_at': stamp},
          prefer: 'return=representation',
        ),
      ) as List;
      if (rows.isEmpty || session?.userId != s.userId || _stamp != seen) return;
      await _markSynced(stamp);
      notifyListeners();
    } catch (e) {
      debugPrint('上傳失敗：$e');
    }
  }

  static String _newStamp() => DateTime.now().toUtc().toIso8601String();

  Future<void> _markSynced(String stamp) {
    lastSync = DateTime.now();
    _stamp = stamp;
    return _saveSync();
  }

  Future<void> _forgetSync() {
    lastSync = null;
    _stamp = null;
    return _saveSync();
  }

  Future<void> _saveSync() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // 拿到之後才讀目前的值，晚一步的寫入不會蓋回舊的
      final at = lastSync, stamp = _stamp;
      await Future.wait([
        at == null
            ? prefs.remove(_lastSyncKey)
            : prefs.setString(_lastSyncKey, at.toUtc().toIso8601String()),
        stamp == null
            ? prefs.remove(_stampKey)
            : prefs.setString(_stampKey, stamp),
      ]);
    } catch (e) {
      debugPrint('同步時間儲存失敗：$e');
    }
  }

  Uri _rest(String path, [Map<String, String>? query]) =>
      Uri.parse('${CloudConfig.url}/rest/v1/$path')
          .replace(queryParameters: query);

  Future<void> _upload(String owner, String stamp) async {
    await _send(
      _rest('juango_user_backups'),
      'POST',
      json: {
        'user_id': owner,
        'data': AppStore.shared.fullBackup(),
        'updated_at': stamp,
      },
      prefer: 'resolution=merge-duplicates,return=minimal',
    );
  }

  Future<BackupFile?> _download() async {
    final rows = jsonDecode(
      await _send(_rest('juango_user_backups', {'select': 'data'}), 'GET'),
    ) as List;
    if (rows.isEmpty) return null;
    final data = (rows.first as Map<String, dynamic>)['data'];
    try {
      return AppStore.parseMap(data as Map<String, dynamic>?);
    } on FormatException catch (e) {
      throw CloudFailure(
        e.message.contains('較新版')
            ? '雲端備份由較新版本的 JuanGo 建立，請先更新 App'
            : '雲端資料格式錯誤',
      );
    } on TypeError {
      throw const CloudFailure('雲端資料格式錯誤');
    }
  }

  // MARK: 單字上限

  /// supabase/24_單字上限提醒.sql：超過上限時把單字數告訴伺服器（寄提醒信用），回傳這個帳號開始超過的時間
  /// （換手機也一樣）。沒超過、Pro、沒網路或後端還沒開好時是 null
  Future<DateTime?> reportQuota(int used, DateTime? since) async {
    try {
      final j = await rpc('quota_report', {
        'p_used': used,
        if (since != null) 'p_since': since.toUtc().toIso8601String(),
      }, const Duration(seconds: 10));
      final s = j is Map ? j['over_since'] as num? : null;
      return s == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(s.toInt() * 1000);
    } catch (e) {
      debugPrint('單字上限回報失敗：$e');
      return null;
    }
  }

  // MARK: 對戰

  /// 呼叫 supabase/05_對戰基礎.sql 裡的 battle_* 函式
  /// 公開的表格讀取（GET /rest/v1/<table>），給公開可讀的表用，例如考試日期
  Future<Object?> select(
    String table, {
    Map<String, String> query = const {},
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final body = await _send(_rest(table, query), 'GET', timeout: timeout);
    return body.isEmpty ? null : jsonDecode(body);
  }

  /// 推播登記：沒登入也可以；登入時帶上帳號（supabase/46_推播公告.sql）
  Future<void> push(String name, Map<String, dynamic> args) =>
      _send(_rest('rpc/$name'), 'POST', json: args, auth: signedIn);

  Future<Object?> rpc(
    String name, [
    Map<String, dynamic> args = const {},
    Duration timeout = const Duration(seconds: 30),
    bool auth = true,
  ]) async {
    try {
      final body = await _send(
        _rest('rpc/$name'),
        'POST',
        json: args,
        auth: auth,
        timeout: timeout,
      );
      return body.isEmpty ? null : jsonDecode(body);
    } on _HttpFailure catch (e) {
      if (e.message.contains('Could not find the function')) {
        throw CloudFailure(
          name.startsWith('battle_') ? '對戰伺服器尚未開通' : '此功能尚未開通',
        );
      }
      rethrow;
    }
  }

  // MARK: 分享代碼

  static const _shareCodesKey = 'cloud.shareCodes';
  static const _shareColumns = {'select': 'code,name,word_count,expires_at'};

  /// 上傳一個清單，回傳分享代碼和期限；同一個清單再分享一次會更新同一個代碼，並從現在重新計時。
  /// [hours] 是 1 小時到 1 週；伺服器還沒有這個欄位時照舊是 72 小時
  Future<SharedList> share(
    Map<String, dynamic> listFile,
    String key, {
    int hours = 72,
  }) async {
    try {
      return await _share(listFile, key, hours);
    } on _HttpFailure catch (e) {
      if (!e.message.contains("'hours'")) rethrow;
      return _share(listFile, key, null);
    }
  }

  Future<SharedList> _share(
    Map<String, dynamic> listFile,
    String key,
    int? hours,
  ) async {
    final lists = listFile['lists'] as List;
    final raw = lists.isEmpty
        ? '清單'
        : (lists.first as Map)['name'] as String? ?? '清單';
    final name = raw.length > 60 ? raw.substring(0, 60) : raw;
    final body = {
      'name': name,
      'data': listFile,
      'word_count': (listFile['words'] as List).length,
      'hours': ?hours,
    };
    final prefs = await SharedPreferences.getInstance();
    final codes = Map<String, String>.from(
      jsonDecode(prefs.getString(_shareCodesKey) ?? '{}') as Map,
    );
    final old = codes[key];
    if (old != null) {
      final rows = jsonDecode(
        await _send(
          _rest('juango_shared_lists', {'code': 'eq.$old', ..._shareColumns}),
          'PATCH',
          json: body,
          prefer: 'return=representation',
        ),
      ) as List;
      if (rows.isNotEmpty) {
        return SharedList.fromJson(rows.first as Map<String, dynamic>);
      }
    }
    final rows = jsonDecode(
      await _send(
        _rest('juango_shared_lists', _shareColumns),
        'POST',
        json: body,
        prefer: 'return=representation',
      ),
    ) as List;
    if (rows.isEmpty) throw const CloudFailure('建立分享代碼失敗');
    final made = SharedList.fromJson(rows.first as Map<String, dynamic>);
    codes[key] = made.code;
    await prefs.setString(_shareCodesKey, jsonEncode(codes));
    return made;
  }

  /// 不用登入也能用代碼拿清單
  Future<BackupFile> fetch(String code) async {
    final rows = jsonDecode(
      await _send(
        _rest('rpc/get_shared_list'),
        'POST',
        json: {'p_code': code},
        auth: signedIn,
      ),
    ) as List;
    if (rows.isEmpty) {
      throw CloudFailure('找不到代碼「${pretty(code)}」的清單，代碼可能有誤，或已超過分享期限');
    }
    try {
      return AppStore.parseMap(
        (rows.first as Map)['data'] as Map<String, dynamic>?,
      );
    } on FormatException catch (e) {
      throw CloudFailure(e.message);
    } on TypeError {
      throw const CloudFailure('清單格式不正確');
    }
  }

  Future<List<SharedList>> myLists() async {
    final rows = jsonDecode(
      await _send(
        _rest('juango_shared_lists', {
          ..._shareColumns,
          'order': 'updated_at.desc',
        }),
        'GET',
      ),
    ) as List;
    return rows
        .map((r) => SharedList.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Future<void> deleteList(String code) async {
    await _send(_rest('juango_shared_lists', {'code': 'eq.$code'}), 'DELETE');
    final prefs = await SharedPreferences.getInstance();
    final codes = Map<String, String>.from(
      jsonDecode(prefs.getString(_shareCodesKey) ?? '{}') as Map,
    )..removeWhere((_, v) => v == code);
    await prefs.setString(_shareCodesKey, jsonEncode(codes));
  }

  /// "K7Q3P9XM" → "K7Q3-P9XM"
  static String pretty(String code) {
    final c = code.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
    return c.length == 8 ? '${c.substring(0, 4)}-${c.substring(4)}' : c;
  }

  /// 回報單字問題：沒登入也能送。回傳 ok 或 duplicate（已經收過，或今天回報過同一件事）
  Future<String> reportWord(Map<String, dynamic> args) async {
    final body = await _send(
      _rest('rpc/report_word'),
      'POST',
      json: args,
      auth: signedIn,
    );
    final v = jsonDecode(body);
    return v is String ? v : 'ok';
  }

  // MARK: 連線

  Future<String> _send(
    Uri url,
    String method, {
    Map<String, dynamic>? json,
    String? prefer,
    bool auth = true,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final res = await sendBytes(
      url,
      method,
      body: json == null ? null : utf8.encode(jsonEncode(json)),
      prefer: prefer,
      auth: auth,
      timeout: timeout,
    );
    return utf8.decode(res, allowMalformed: true);
  }

  /// 任何要登入的請求，body 自己準備好：課文書架的資料表用 JSON 陣列，Storage 用 JPEG 位元組
  Future<List<int>> sendBytes(
    Uri url,
    String method, {
    List<int>? body,
    String contentType = 'application/json',
    String? prefer,
    Map<String, String> headers = const {},
    bool auth = true,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final bearer = auth ? await _accessToken() : CloudConfig.key;
    final req = http.Request(method, url)
      ..headers.addAll({
        'apikey': CloudConfig.key,
        'Authorization': 'Bearer $bearer',
        'Content-Type': contentType,
        // 後台靠這個看大家用哪個版本、從哪裡下載（登入工作階段會記下 User-Agent）
        'User-Agent': userAgent,
        if (prefer != null) 'Prefer': prefer,
        ...headers,
      });
    if (body != null) req.bodyBytes = body;
    final http.Response res;
    try {
      res = await http.Response.fromStream(
        await _client.send(req).timeout(timeout),
      );
    } catch (_) {
      DevLog.add('cloud', '$method ${url.path} → 沒有回應');
      throw const CloudFailure('無法連線至伺服器，請重試');
    }
    ServerClock.observe(res.headers['date'] ?? res.headers['Date']);
    if (res.statusCode >= 200 && res.statusCode < 300) return res.bodyBytes;
    final text = utf8.decode(res.bodyBytes, allowMalformed: true);
    if (res.statusCode == 429) {
      throw _HttpFailure(429, _quotaMessage(text) ?? '操作過於頻繁，請稍後再試');
    }
    String? message;
    String? passkey;
    try {
      final o = jsonDecode(text) as Map<String, dynamic>;
      passkey = _passkeyMessage(o['error_code']);
      // 捲字伺服器的錯誤是 {error: {code, message}}，其他服務是 error 字串，兩種都要讀
      final err = o['error'];
      message =
          (o['msg'] ??
                  o['message'] ??
                  o['error_description'] ??
                  (err is Map ? err['message'] : err))
              as String?;
    } catch (_) {}
    DevLog.add(
      'cloud',
      '$method ${url.path} → ${res.statusCode} ${message ?? ''}',
    );
    if (passkey != null) throw _HttpFailure(res.statusCode, passkey);
    throw _HttpFailure(
      res.statusCode,
      '${message ?? '伺服器錯誤'}（${res.statusCode}）',
    );
  }
}

class Passkey {
  const Passkey(this.id, this.friendlyName, this.createdAt);
  final String id;
  final String friendlyName;
  final DateTime? createdAt;
  String get name => friendlyName.isEmpty ? '通行密鑰' : friendlyName;

  /// 存在 Android 內建密碼工具裡的。名稱是 Supabase 依存放的工具自動取的；有了就不用再新增（iPhone 的 onThisSystem 看 Apple）
  bool get onThisSystem =>
      const ['Google Password Manager', 'Samsung Pass'].contains(friendlyName);

  /// 存在 Apple「密碼」裡的，Android 用不到。1Password 這類兩邊都能用，不算
  bool get onOtherSystem =>
      const ['Apple Passwords', 'iCloud Keychain'].any(friendlyName.startsWith);
}

/// 雲端 AI 額度用完（{error: {code: "quota", message}}）：伺服器會說是今天還是本週
String? _quotaMessage(String body) {
  try {
    final e = (jsonDecode(body) as Map)['error'];
    return e is Map && e['code'] == 'quota' ? e['message'] as String? : null;
  } catch (_) {
    return null;
  }
}

class _HttpFailure extends CloudFailure {
  const _HttpFailure(this.status, super.message);
  final int status;
}

/// 自己分享出去的清單
/// 「1 週」「3 天」「1 天 6 小時」「5 小時」
String hoursText(int h) {
  if (h == 168) return '1 週';
  final d = h ~/ 24, r = h % 24;
  return [if (d > 0) '$d 天', if (r > 0 || d == 0) '$r 小時'].join(' ');
}

class SharedList {
  SharedList({
    required this.code,
    required this.name,
    required this.wordCount,
    this.expiresAt,
  });
  factory SharedList.fromJson(Map<String, dynamic> j) => SharedList(
    code: j['code'] as String,
    name: j['name'] as String? ?? '',
    wordCount: j['word_count'] as int? ?? 0,
    expiresAt: DateTime.tryParse(j['expires_at'] as String? ?? ''),
  );
  final String code, name;
  final int wordCount;
  final DateTime? expiresAt;

  /// 「剩 5 小時」「剩 3 天」
  String get left => '剩 ${hoursText(hoursLeft)}';

  /// 還剩幾小時失效（無條件進位，過期是 0）
  int get hoursLeft {
    final e = expiresAt;
    if (e == null) return 72;
    final m = e.difference(DateTime.now()).inMinutes;
    return m <= 0 ? 0 : (m + 59) ~/ 60;
  }
}
