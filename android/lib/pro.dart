// 捲字 Pro 和 GOs PRO：方案、目前狀態、付費牆和「設定 › 捲字 Pro」。排版照 iOS 版 Pro.swift。
// 購買走 RevenueCat。沒登入用匿名 ID（記在這支手機的 Google 帳號）；登入後 App User ID 是 Supabase user id，
// 匿名時買的先問過才合併。伺服器的紀錄由 webhook 寫
// （supabase/functions/revenuecat-webhook）。金鑰還沒填時，購買和恢復購買會說明商店還沒開通。

import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ink.dart';
import 'account_page.dart';
import 'cloud.dart';
import 'dev_demo.dart';
import 'pro_celebration.dart';
import 'textbook.dart' show Shelf;
import 'theme.dart';
import 'widgets.dart';
import 'word_quota.dart' show appNavigator;
import 'sf_icons.dart';

/// 「捲字 Dev」（套件名以 .dev 結尾），main() 開頭讀一次
bool isDevApp = false;

Future<void> readDevApp() async {
  try {
    final name = await const MethodChannel('juango/system')
        .invokeMethod<String>('package');
    isDevApp = name?.endsWith('.dev') ?? false;
  } catch (_) {}
}

/// RevenueCat › Project settings › API keys 的 **Google Play 公開金鑰**（goog_ 開頭，可以放在 App 裡；
/// sk_ 開頭的密鑰不能）。空的代表商店還沒開通
const revenueCatKey = 'goog_RoUDLCllXtajIulyVmNkayUwWcC';

/// 捲字 Pro 只解鎖捲字；GOs PRO 解鎖 HowWeiChi 所有 App，包括之後推出的
enum ProPlan {
  juango('捲字 Pro', '只有捲字', 'juango'),
  gos('GOs PRO', '捲字與 GOs PRO 合作服務', 'gos');

  const ProPlan(this.label, this.blurb, this._id);
  final String label, blurb, _id;

  /// 商店的商品 ID（App Store 和 Google Play 相同）
  String productId(ProPeriod p) => '$_id.pro_${p.name}';
}

enum ProPeriod {
  monthly('月'),
  yearly('年');

  const ProPeriod(this.unit);
  final String unit;
}

/// 收在「更多方案」裡、不會自動續訂的方案
enum ProExtra {
  /// 180 天考前衝刺包：Google Play 訂閱底下的預付方案（效期 6 個月）；iOS 是非續訂型訂閱。再買天數會疊加
  pass180(
    '180 天考前衝刺包',
    'juango.pass_180',
    '捲字 Pro 180 天，不自動續訂，無試用期。再次購買時天數累加。',
  ),

  /// 火星贊助者：消耗型單次贊助，不解鎖功能，只給「火星贊助者」徽章，可以重複買
  tipMars('火星贊助者', 'juango.tip.mars', '單次贊助，不解鎖功能，可獲得「火星贊助者」徽章，並可重複贊助。');

  const ProExtra(this.label, this.productId, this.blurb);
  final String label, productId, blurb;
}

/// 已經做好的付費功能，開發版可以在「開發者選項」一個個關掉
enum ProFeature {
  words('「我的單字」不限數量'),
  battles('單字對戰不限場次'),
  textbook('課文書架不限課數'),
  bookWords('課本單字不限課數'),
  aiFix('課文 AI 修正'),
  cloudAI('雲端 AI 翻譯與例句'),
  stats('進階分析');

  const ProFeature(this.title);
  final String title;
}

class ProStore extends ChangeNotifier {
  ProStore._() {
    unawaited(_loadDev());
    // 登入、登出、拿到帳號資訊時 Pro 狀態跟著變
    Cloud.shared.addListener(() {
      unawaited(_syncStore());
      notifyListeners();
    });
    unawaited(_syncStore());
  }

  /// 開發者選項關掉的功能，照免費版運作
  final Set<ProFeature> devOff = {};

  bool has(ProFeature f) => isPro && !(devUnlocked && devOff.contains(f));

  /// 開發者選項的 Pro 總開關：關掉就整個變成免費版
  bool devPro = true;

  Future<void> setDevPro(bool on) async {
    devPro = on;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool('dev.pro', on);
    await _pauseBattles(!has(ProFeature.battles));
  }

  /// 開發者選項打開的測試功能
  final Set<DevSwitch> devOn = {};

  bool dev(DevSwitch s) => devUnlocked && devOn.contains(s);

  Future<void> setDevSwitch(DevSwitch s, bool on) async {
    // 同一組只能擇一的（額度、徽章、單字上限），開一個就關掉其他的
    if (on && s.group.exclusive) devOn.removeWhere((x) => x.group == s.group);
    on ? devOn.add(s) : devOn.remove(s);
    // 自動標註切換後重算
    if (s.group == DevGroup.marks) Shelf.shared.marksCache.clear();
    notifyListeners();
    await (await SharedPreferences.getInstance()).setStringList('dev.on', [
      for (final x in devOn) x.name,
    ]);
  }

  Future<void> _loadDev() async {
    final prefs = await SharedPreferences.getInstance();
    final off = prefs.getStringList('dev.proOff') ?? const [];
    final on = prefs.getStringList('dev.on') ?? const [];
    devPro = prefs.getBool('dev.pro') ?? true;
    _tipInStore = prefs.getBool('pro.tip') ?? false;
    _tipOwner = prefs.getString('pro.tipOwner');
    devOff.addAll(ProFeature.values.where((f) => off.contains(f.name)));
    devOn.addAll(DevSwitch.values.where((s) => on.contains(s.name)));
    notifyListeners();
  }

  Future<void> setDev(ProFeature f, bool on) async {
    on ? devOff.remove(f) : devOff.add(f);
    notifyListeners();
    await (await SharedPreferences.getInstance()).setStringList('dev.proOff', [
      for (final x in devOff) x.name,
    ]);
    if (f == ProFeature.battles) await _pauseBattles(!has(f));
  }

  /// 對戰每天的場次是伺服器算的，只對 battle_unlimited 裡的測試帳號有效
  Future<void> _pauseBattles(bool paused) async {
    try {
      await Cloud.shared.rpc('battle_dev_limit', {
        'p_paused': paused,
      }, const Duration(seconds: 10));
    } catch (e) {
      debugPrint('開發者選項：對戰場次沒有改成功：$e');
    }
  }

  static final shared = ProStore._();

  /// 商店說目前有效的訂閱；伺服器的 webhook 晚幾秒到，先靠這個解鎖
  ProPlan? _bought;

  /// 這個帳號有的方案：開發帳號是 GOs PRO，再來看伺服器（訂閱、衝刺包、兌換碼、活動）和商店，有 GOs 就算 GOs
  ProPlan? get plan {
    if (devUnlocked) return devPro ? ProPlan.gos : null;
    final server = _serverPlan;
    if (server == ProPlan.gos || _bought == ProPlan.gos) return ProPlan.gos;
    return server ?? _bought;
  }

  /// 伺服器算的方案（my_account 的 plan）
  ProPlan? get _serverPlan => switch (Cloud.shared.account?['plan']) {
    'gos' => ProPlan.gos,
    'juango' => ProPlan.juango,
    _ => null,
  };
  DateTime? get expires =>
      DateTime.tryParse('${Cloud.shared.account?['expires_at'] ?? ''}')
          ?.toLocal() ??
      _localExpires;

  /// 開發版的 GOs PRO 和開發者選項：要「捲字 Dev」而且登入開發者帳號（伺服器的 juango_dev_testers），
  /// 只有其中一項就和一般使用者一樣
  bool get devUnlocked =>
      isDevApp &&
      Cloud.shared.signedIn &&
      Cloud.shared.account?['tester'] == true;

  bool get isPro => plan != null;

  static const notOpen = '目前無法取得訂閱方案，請稍後再試。';

  /// 登入多了什麼；不登入也能買
  static const signInReason =
      '未登入亦可購買，紀錄儲存於此裝置的 Google 帳號。登入後可合併至捲字帳號，以便更換手機或於 iPhone 使用；AI 與對戰等雲端功能亦需登入。';

  static const localDone = '購買完成。購買紀錄儲存於此裝置的 Google 帳號；如需於其他裝置使用，登入後可合併至捲字帳號。';

  /// 這個 Google 帳號還能不能用 7 天免費試用（每個訂閱群組一生一次）。
  /// Google Play 只會把有資格的人的試用優惠傳回來；商店還沒開通前一律 false，付費牆就不寫「免費試用」
  bool introEligible = false;

  // MARK: RevenueCat

  /// RevenueCat 現在登入的帳號（Supabase user id）；null 是匿名或沒開通
  String? _storeUser;
  bool _configured = false;
  Future<void> _storeQueue = Future.value();

  /// 登入了但還沒合併這支手機匿名時買的東西：設定 › 捲字 Pro 留一個合併按鈕
  bool canMerge = false;

  /// 匿名時的到期日（衝刺包在商店沒有到期日，照伺服器的算法往後加）
  DateTime? _localExpires;

  /// 商店的商品，拿來顯示當地價格
  final Map<String, StoreProduct> products = {};

  /// 商店還沒回答前顯示「—」
  String price(String id) => products[id]?.priceString ?? '—';

  /// 讓 RevenueCat 跟著 App 的登入、登出。排隊做，免得登入登出交錯
  Future<void> _syncStore() {
    // 沒有 Google Play 的地方（在電腦上跑測試）不碰商店
    if (revenueCatKey.isEmpty || !Platform.isAndroid) return Future.value();
    return _storeQueue = _storeQueue.then((_) => _applySession());
  }

  /// 贊助過火星贊助者：這支手機的商店紀錄，或帳號在伺服器上的紀錄（存著帳號 ID，離線也看得到，換帳號就不算）
  bool _tipInStore = false;
  String? _tipOwner, _tipAsked;
  bool get supporter =>
      dev(DevSwitch.marsBadge) ||
      _tipInStore ||
      (_tipOwner != null && _tipOwner == Cloud.shared.session?.userId);

  @visibleForTesting
  Future<void> loadSupporter(String user) async {
    // 帳號資訊每次更新都會走到這裡，一次開 App 問一次就夠
    if (_tipAsked == user) return;
    _tipAsked = user;
    try {
      final r = await Cloud.shared.rpc(
        'my_subscription',
        const {},
        const Duration(seconds: 10),
      );
      if (r is! Map) return;
      if (r['supporter'] == true) {
        _tipOwner = user;
      } else if (_tipOwner == user) {
        _tipOwner = null;
      }
      final prefs = await SharedPreferences.getInstance();
      final owner = _tipOwner;
      owner == null
          ? await prefs.remove('pro.tipOwner')
          : await prefs.setString('pro.tipOwner', owner);
      notifyListeners();
    } catch (e) {
      _tipAsked = null;
      debugPrint('贊助紀錄沒有讀到：$e');
    }
  }

  Future<void> _applySession() async {
    final user = Cloud.shared.session?.userId;
    if (user != null) unawaited(loadSupporter(user));
    try {
      if (!_configured) {
        // 不帶 appUserID：SDK 沿用上次的（匿名或帳號）
        await Purchases.configure(PurchasesConfiguration(revenueCatKey));
        _configured = true;
        Purchases.addCustomerInfoUpdateListener((i) => unawaited(_apply(i)));
      }
      final anonymous = await Purchases.isAnonymous;
      if (user == null) {
        _storeUser = null;
        canMerge = false;
        await _apply(
          anonymous
              ? await Purchases.getCustomerInfo()
              : await Purchases.logOut(),
        );
        return;
      }
      if (anonymous && _hasPurchases(await Purchases.getCustomerInfo())) {
        _storeUser = null;
        await _apply(await Purchases.getCustomerInfo());
        if (!canMerge) {
          canMerge = true;
          final kept = (await SharedPreferences.getInstance()).getString(
            'pro.keepLocal',
          );
          if (kept != user) unawaited(offerMerge());
        }
      } else {
        if (await Purchases.appUserID != user) {
          await _apply((await Purchases.logIn(user)).customerInfo);
        }
        _signedInStore(user);
        await _apply(await Purchases.getCustomerInfo());
      }
      await _claim(user);
    } catch (e) {
      debugPrint('RevenueCat 登入狀態沒有更新：$e');
    } finally {
      notifyListeners();
    }
  }

  void _signedInStore(String user) {
    _storeUser = user;
    canMerge = false;
    _localExpires = null;
  }

  bool _hasPurchases(CustomerInfo info) =>
      info.activeSubscriptions.isNotEmpty ||
      info.nonSubscriptionTransactions.any(
        (t) => t.productIdentifier == ProExtra.tipMars.productId,
      ) ||
      (_passEnd(info)?.isAfter(DateTime.now()) ?? false);

  /// 衝刺包用到什麼時候：每包從「購買時間」和「原本到期日」較晚者往後加 180 天
  DateTime? _passEnd(CustomerInfo info) {
    final bought = [
      for (final t in info.nonSubscriptionTransactions)
        if (_base(t.productIdentifier) == ProExtra.pass180.productId)
          DateTime.parse(t.purchaseDate),
    ]..sort();
    if (bought.isEmpty) return null;
    var end = DateTime(2000);
    for (final e in info.allExpirationDates.entries) {
      final d = DateTime.tryParse(e.value ?? '');
      if (e.key.contains('.pro_') && d != null && d.isAfter(end)) end = d;
    }
    for (final at in bought) {
      end = (at.isAfter(end) ? at : end).add(const Duration(days: 180));
    }
    return end;
  }

  Future<void> _apply(CustomerInfo info) async {
    final ids = info.activeSubscriptions;
    final sub = ids.any((x) => x.startsWith('gos.pro_'))
        ? ProPlan.gos
        : ids.any((x) => x.startsWith('juango.pro_'))
        ? ProPlan.juango
        : null;
    // 登入後衝刺包由伺服器算（它知道退款）
    var pass = await Purchases.isAnonymous ? _passEnd(info) : null;
    if (pass != null && !pass.isAfter(DateTime.now())) pass = null;
    _bought = sub ?? (pass != null ? ProPlan.juango : null);
    final tip = info.nonSubscriptionTransactions.any(
      (t) => _base(t.productIdentifier) == ProExtra.tipMars.productId,
    );
    if (tip != _tipInStore) {
      _tipInStore = tip;
      unawaited(
        SharedPreferences.getInstance().then((p) => p.setBool('pro.tip', tip)),
      );
    }
    final ends = [
      ?pass,
      for (final id in ids)
        ?DateTime.tryParse(info.allExpirationDates[id] ?? ''),
    ]..sort();
    _localExpires = ends.lastOrNull?.toLocal();
    notifyListeners();
  }

  /// 問要不要把匿名時買的合併到剛登入的帳號
  Future<void> offerMerge() async {
    final c = appNavigator.currentContext;
    if (c == null) return;
    await showAlert(
      c,
      '將購買合併至帳號？',
      message:
          '此裝置有登入前的購買紀錄。合併至 ${Cloud.shared.session?.email ?? '這個帳號'} 後，更換手機仍可使用。',
      actions: [
        AlertAction('暫不', onTap: () => unawaited(_keepLocal())),
        AlertAction(
          '合併',
          bold: true,
          onTap: () => unawaited(_mergeAndReport()),
        ),
      ],
    );
  }

  Future<void> _keepLocal() async {
    final user = Cloud.shared.session?.userId;
    if (user != null) {
      await (await SharedPreferences.getInstance()).setString(
        'pro.keepLocal',
        user,
      );
    }
  }

  Future<void> _mergeAndReport() async {
    try {
      await merge();
    } catch (e) {
      final c = appNavigator.currentContext;
      if (c != null && c.mounted) await showAlert(c, '無法完成', message: '$e');
    }
  }

  /// 匿名時買的移到帳號；伺服器靠 juango_store_claim 知道
  Future<void> merge() async {
    final user = Cloud.shared.session?.userId;
    if (user == null || !_configured || !await Purchases.isAnonymous) return;
    final prefs = await SharedPreferences.getInstance();
    final anonymous = await Purchases.appUserID;
    await prefs.setStringList(
      'pro.claim.$user',
      {...?prefs.getStringList('pro.claim.$user'), anonymous}.toList(),
    );
    try {
      await Purchases.logIn(user);
      // RevenueCat 早就認識的帳號 logIn 不會併過去：送一次收據讓購買轉移
      await Purchases.syncPurchasesForResult();
      _signedInStore(user);
      await _apply(await Purchases.getCustomerInfo());
    } on PlatformException catch (e) {
      throw '合併未完成：${e.message ?? e.code}';
    }
    await prefs.remove('pro.keepLocal');
    await _claim(user);
    await Cloud.shared.loadAccount();
  }

  /// 之後開 App 也會再問一次：webhook 可能比合併晚到
  Future<void> _claim(String user) async {
    final prefs = await SharedPreferences.getInstance();
    for (final anonymous
        in prefs.getStringList('pro.claim.$user') ?? const []) {
      try {
        await Cloud.shared.rpc('juango_store_claim', {
          'p_anon': anonymous,
        }, const Duration(seconds: 10));
      } catch (e) {
        debugPrint('匿名購買還沒認領：$e');
      }
    }
  }

  Future<void> _ready() async {
    await _syncStore();
    if (!_configured) throw notOpen;
  }

  Future<void> loadProducts() async {
    try {
      await _ready();
      final ids = [
        for (final p in ProPlan.values)
          for (final x in ProPeriod.values) p.productId(x),
        ProExtra.pass180.productId,
      ];
      final found = [
        ...await Purchases.getProducts(ids),
        ...await Purchases.getProducts([
          for (final e in ProExtra.values) e.productId,
        ], productCategory: ProductCategory.nonSubscription),
      ];
      for (final p in found) {
        products[_base(p.identifier)] = p;
      }
      notifyListeners();
    } catch (e) {
      debugPrint('拿不到商品價格：$e');
    }
  }

  /// Google Play 的商品 ID 帶 base plan（juango.pro_monthly:monthly），比對時去掉
  static String _base(String id) => id.split(':').first;

  Future<StoreProduct?> _product(String id, ProductCategory category) async {
    final found = await Purchases.getProducts([id], productCategory: category);
    for (final p in found) {
      if (_base(p.identifier) == id) return p;
    }
    return null;
  }

  /// 目前在 Google Play 有效的訂閱（App Store 買的換不了方案，不算）
  Future<List<String>> _playSubscriptions() async => [
    for (final e
        in (await Purchases.getCustomerInfo())
            .subscriptionsByProductIdentifier
            .entries)
      if (e.value.isActive && e.value.store == Store.playStore) _base(e.key),
  ];

  /// 回傳 false 是使用者自己取消
  Future<bool> _buy(
    StoreProduct product, [
    StoreProductChangeInfo? change,
  ]) async {
    try {
      final result = await Purchases.purchase(
        PurchaseParams.storeProduct(product, productChangeInfo: change),
      );
      await _apply(result.customerInfo);
      return true;
    } on PlatformException catch (e) {
      switch (PurchasesErrorHelper.getErrorCode(e)) {
        case PurchasesErrorCode.purchaseCancelledError:
          return false;
        case PurchasesErrorCode.paymentPendingError:
          throw '付款處理中，完成後將自動開通 Pro。';
        case PurchasesErrorCode.productAlreadyPurchasedError:
          // 「你已訂閱過此內容」畫面按取消時 Play 回這個錯誤（對應 iOS 的 storeProblemError，審查 2.1(b)）：
          // 權益已經有效就當作取消靜默處理，否則才是真的失敗
          final info = await Purchases.getCustomerInfo();
          await _apply(info);
          final id = _base(product.identifier);
          if (info.activeSubscriptions.any((s) => _base(s) == id)) return false;
          throw '購買未完成，請稍後再試。';
        default:
          throw '購買未完成：${e.message ?? e.code}';
      }
    }
  }

  /// webhook 通常幾秒到一分鐘：重問伺服器幾次，直到 [done]
  Future<bool> _waitServer(bool Function() done) async {
    for (var i = 0; i < 6; i++) {
      await Cloud.shared.loadAccount();
      if (done()) return true;
      await Future<void>.delayed(const Duration(seconds: 3));
    }
    return false;
  }

  /// null 是取消了
  Future<ProPurchase?> purchase(ProPlan plan, ProPeriod period) async {
    await _ready();
    final id = plan.productId(period);
    final product = await _product(id, ProductCategory.subscription);
    if (product == null) throw notOpen;
    // 換方案要帶舊的訂閱，不然會變成兩個訂閱一起扣款
    final old = (await _playSubscriptions())
        .where((x) => x != id && x.contains('.pro_'))
        .firstOrNull;
    final bought = await _buy(
      product,
      old == null
          ? null
          : StoreProductChangeInfo(
              old,
              replacementMode: StoreReplacementMode.withTimeProration,
            ),
    );
    if (!bought) return null;
    if (_storeUser != null) unawaited(Cloud.shared.loadAccount());
    return ProPurchase(
      plan == ProPlan.gos ? ProPurchaseKind.gos : ProPurchaseKind.juango,
      note: _storeUser == null ? localDone : null,
    );
  }

  /// null 是取消了
  Future<ProPurchase?> purchaseExtra(ProExtra extra) async {
    await _ready();
    final before = expires;
    var product = await _product(
      extra.productId,
      ProductCategory.nonSubscription,
    );
    StoreProductChangeInfo? change;
    // 衝刺包在 Play 也可能設成訂閱底下的預付方案
    if (product == null && extra == ProExtra.pass180) {
      product = await _product(extra.productId, ProductCategory.subscription);
      if ((await _playSubscriptions()).contains(extra.productId)) {
        change = StoreProductChangeInfo(
          extra.productId,
          replacementMode: StoreReplacementMode.chargeFullPrice,
        );
      }
    }
    if (product == null) throw notOpen;
    if (!await _buy(product, change)) return null;
    if (extra == ProExtra.tipMars) {
      return const ProPurchase(ProPurchaseKind.mars);
    }
    if (_storeUser == null) {
      return const ProPurchase(ProPurchaseKind.pass180, note: localDone);
    }
    // 不等伺服器：慶祝畫面先出來，天數晚幾秒到
    unawaited(_waitServer(() => expires != before));
    return const ProPurchase(
      ProPurchaseKind.pass180,
      note: '付款已完成，捲字 Pro 通常於數分鐘內開通。',
    );
  }

  Future<String?> restore() async {
    await _ready();
    try {
      await _apply(await Purchases.restorePurchases());
    } on PlatformException catch (e) {
      throw '恢復購買未完成：${e.message ?? e.code}';
    }
    if (_storeUser == null) {
      return plan != null ? '已恢復購買。' : '查無可恢復的購買項目。若以 Email 購買，請先登入。';
    }
    // 商店說沒有的話，再等伺服器（衝刺包、轉移過來的紀錄只有伺服器知道）
    final found = plan != null || await _waitServer(() => plan != null);
    return found ? '已恢復購買。' : '查無可恢復的購買項目。';
  }

  Future<void> checkIntroEligibility() async {
    try {
      await _ready();
      final products = await Purchases.getProducts([
        for (final p in ProPlan.values)
          for (final x in ProPeriod.values) p.productId(x),
      ]);
      introEligible = products.any((p) => p.defaultOption?.freePhase != null);
    } catch (_) {
      introEligible = false;
    }
    notifyListeners();
  }

  static final terms = Uri.parse('https://howweichi.me/terms/');
  static final privacy = Uri.parse('https://howweichi.me/privacy/');
  static final manage = Uri.parse(
    'https://play.google.com/store/account/subscriptions?package=me.howweichi.juango',
  );
  static final redeem = Uri.parse('https://play.google.com/redeem');
}

Future<void> _open(Uri u) => launchUrl(u, mode: LaunchMode.externalApplication);

// MARK: 付費牆

class ProPaywall extends StatefulWidget {
  const ProPaywall({super.key});
  @override
  State<ProPaywall> createState() => _ProPaywallState();
}

class _ProPaywallState extends State<ProPaywall> {
  ProPlan _plan = ProPlan.gos;
  ProPeriod _period = ProPeriod.yearly;
  bool _busy = false;
  ProStore get _pro => ProStore.shared;

  /// 買了的方案；開發版的解鎖不算，付費牆才能完整展示
  ProPlan? get _held => _pro.devUnlocked ? null : _pro.plan;

  /// 只有商店確認有試用資格才寫「7 天免費試用」
  bool get _trial => _pro.introEligible && _held == null;

  // 登入頁回來後，付費牆的登入說明要跟著消失
  void _changed() => setState(() {});

  @override
  void initState() {
    super.initState();
    _pro.addListener(_changed);
    unawaited(_pro.checkIntroEligibility());
    unawaited(_pro.loadProducts());
  }

  @override
  void dispose() {
    _pro.removeListener(_changed);
    super.dispose();
  }

  void _signIn() => unawaited(pushPage(context, const AccountPage()));

  Future<void> _run(Future<String?> Function() f) async {
    setState(() => _busy = true);
    try {
      final done = await f();
      if (done != null && mounted) await showAlert(context, done);
    } catch (e) {
      if (mounted) await showAlert(context, '無法完成', message: '$e');
    }
    if (mounted) setState(() => _busy = false);
  }

  /// 買成功了：播慶祝畫面，關掉時付費頁一起關
  Future<void> _buy(Future<ProPurchase?> Function() f) async {
    setState(() => _busy = true);
    try {
      final bought = await f();
      if (bought != null && mounted) {
        await presentFull(context, ProCelebrationPage(bought));
        if (mounted) Navigator.of(context).pop();
        return;
      }
    } catch (e) {
      if (mounted) await showAlert(context, '無法完成', message: '$e');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final owned = _held == ProPlan.gos;
    final upgrade = _held == ProPlan.juango;
    final price = _pro.price(_plan.productId(_period));
    return NavPage(
      // iOS 付費牆沒有導覽列標題，只有右上角的關閉
      close: true,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            child: Column(
              children: [
                Icon(SFIcons.sparkles, size: 40, color: p.accent),
                const SizedBox(height: 8),
                Text(
                  owned ? '捲字 Pro' : (upgrade ? '升級到 GOs PRO' : '解鎖捲字 Pro'),
                  style: ts(F.title, w: w7, c: p.ink),
                ),
                const SizedBox(height: 8),
                Text(
                  '大考詞彙與考古題永久免費，捲字 Pro 提供額外進階功能。',
                  textAlign: TextAlign.center,
                  style: ts(F.sub, c: p.sec),
                ),
                const SizedBox(height: 22),
                if (owned)
                  _box(
                    p,
                    Column(
                      children: [
                        Text(
                          '您已擁有 GOs PRO',
                          style: ts(F.headline, w: w6, c: p.ink),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _pro.devUnlocked
                              ? '開發版已解鎖所有 Pro 功能。'
                              : '可使用捲字 Pro 與 GOs PRO 合作服務的完整功能。',
                          textAlign: TextAlign.center,
                          style: ts(F.sub, c: p.sec),
                        ),
                      ],
                    ),
                  )
                else ...[
                  Segmented<ProPeriod>(
                    items: const [
                      (ProPeriod.monthly, '月繳'),
                      (ProPeriod.yearly, '年繳'),
                    ],
                    value: _period,
                    onChanged: (v) => setState(() => _period = v),
                  ),
                  const SizedBox(height: 22),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: _card(p, ProPlan.juango)),
                        const SizedBox(width: 12),
                        Expanded(child: _card(p, ProPlan.gos)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    child: Text(
                      '解鎖捲字 Pro 與 GOs PRO 合作服務完整功能。',
                      style: ts(F.foot, c: p.sec),
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                _box(
                  p,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _feature(
                        p,
                        SFIcons.infinity,
                        '「我的單字」不限數量',
                        '免費版最多 1000 個',
                      ),
                      _feature(
                        p,
                        SFIcons.characterBubble,
                        'AI 智慧引擎',
                        '智慧例句、掃描校對與免填 Key 翻譯',
                      ),
                      _feature(p, SFIcons.boltFill, '單字對戰不限場次', '免費版每天 10 場'),
                      _feature(
                        p,
                        SFIcons.booksVertical,
                        '課文書架與課本單字不限課數',
                        '免費版各可試用 1 課（課文 3 頁）',
                      ),
                      _feature(
                        p,
                        SFIcons.chartBar,
                        '進階分析',
                        '考試進度預估、弱點分析、每週報告',
                        last: true,
                      ),
                    ],
                  ),
                ),
                if (!Cloud.shared.signedIn) ...[
                  const SizedBox(height: 22),
                  _box(
                    p,
                    Column(
                      children: [
                        Text(
                          '未登入亦可購買',
                          style: ts(F.sub, w: w6, c: p.ink),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          ProStore.signInReason,
                          textAlign: TextAlign.center,
                          style: ts(F.cap, c: p.sec),
                        ),
                        const SizedBox(height: 10),
                        PillButton(
                          label: '登入 Email',
                          height: 36,
                          fg: p.accent,
                          onTap: _signIn,
                        ),
                      ],
                    ),
                  ),
                ],
                if (!owned) ...[
                  const SizedBox(height: 22),
                  PrimaryButton(
                    label: upgrade
                        ? '升級到 GOs PRO'
                        : (_trial ? '免費試用 7 天' : '訂閱 ${_plan.label}'),
                    width: double.infinity,
                    onTap: _busy
                        ? null
                        : () => _buy(() => _pro.purchase(_plan, _period)),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    upgrade
                        ? '改為 $price / ${_period.unit}，捲字 Pro 剩餘費用由 Google Play 按比例折抵。'
                        : _trial
                        ? '試用 7 天後 $price / ${_period.unit}，自動續訂。'
                        : '$price / ${_period.unit}，自動續訂。',
                    textAlign: TextAlign.center,
                    style: ts(F.foot, c: p.sec),
                  ),
                ],
                const SizedBox(height: 22),
                _more(p, owned),
                const SizedBox(height: 22),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _link(p, '恢復購買', () => _run(_pro.restore)),
                    const SizedBox(width: 22),
                    _link(p, '有兌換碼？', () => unawaited(_open(ProStore.redeem))),
                  ],
                ),
                const SizedBox(height: 22),
                Text(
                  '${_trial ? '首次訂閱可免費試用 7 天，試用結束才開始扣款。' : ''}月繳與年繳會自動續訂：目前期間結束前 24 小時內自動扣款續訂，可隨時在 Google Play 的「付款和訂閱 › 訂閱」取消。180 天考前衝刺包與火星贊助者不會自動扣款。',
                  textAlign: TextAlign.center,
                  style: ts(F.cap, c: p.sec),
                ),
                const SizedBox(height: 8),
                Text(
                  'Pro 到期後不會刪除任何單字：超過 1000 個時暫停新增，原有單字仍可瀏覽與複習。',
                  textAlign: TextAlign.center,
                  style: ts(F.cap, c: p.sec),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _link(p, '服務條款', () => _open(ProStore.terms), small: true),
                    const SizedBox(width: 16),
                    _link(
                      p,
                      '隱私權政策',
                      () => _open(ProStore.privacy),
                      small: true,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// 「更多方案」：預設收合，主畫面只留兩個訂閱。GOs PRO 已含衝刺包的內容，只列贊助並直接展開
  Widget _more(Palette p, bool owned) => InkBox(
    radius: Radii.lg,
    // ExpansionTile 需要 Material 祖先來畫水波，這裡用透明的 Material
    child: Material(
      type: MaterialType.transparency,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: ValueKey(owned),
          initiallyExpanded: owned,
          tilePadding: const EdgeInsets.symmetric(horizontal: 16),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          iconColor: p.ink,
          collapsedIconColor: p.ink,
          title: Text(
            owned ? '贊助捲字' : '更多方案',
            style: ts(F.sub, w: w6, c: p.ink),
          ),
          children: [
            for (final e in ProExtra.values.where(
              (e) => !owned || e == ProExtra.tipMars,
            ))
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.label,
                            style: ts(F.sub, w: w6, c: p.ink),
                          ),
                          const SizedBox(height: 3),
                          Text(e.blurb, style: ts(F.cap, c: p.sec)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    PillButton(
                      height: 36,
                      fg: p.accent,
                      onTap: _busy
                          ? null
                          : () => _buy(() => _pro.purchaseExtra(e)),
                      child: Text(
                        _pro.price(e.productId),
                        style: ts(F.sub, w: w7, c: p.accent),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _box(Palette p, Widget child) => InkBox(
    padding: const EdgeInsets.all(18),
    child: SizedBox(width: double.infinity, child: child),
  );

  Widget _card(Palette p, ProPlan plan) {
    final selected = _plan == plan, current = _held == plan;
    final product = _pro.products[plan.productId(_period)];
    return Semantics(
      selected: selected,
      button: true,
      child: Tap(
        onTap: current ? null : () => setState(() => _plan = plan),
        card: (shift) => Opacity(
          opacity: current ? .6 : 1,
          child: Container(
            height: double.infinity,
            padding: const EdgeInsets.all(14),
            // 墨線卡片；選中的方案外框換成主題色加粗（iOS 的 outlinedHardShadow(border:)）
            decoration: inkDecoration(p, radius: Radii.lg, shift: shift),
            foregroundDecoration: selected
                ? ShapeDecoration(
                    shape: inkShape(Radii.lg, outline: p.accent, width: 2.5),
                  )
                : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        plan.label,
                        style: ts(F.headline, w: w6, c: p.ink),
                      ),
                    ),
                    if (plan == ProPlan.gos && !current)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: inkDecoration(
                          p,
                          fill: p.accent,
                          radius: 99,
                        ),
                        child: Text(
                          '推薦',
                          style: ts(F.cap2, w: w7, c: p.onAccent),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(plan.blurb, style: ts(F.cap, c: p.sec)),
                const SizedBox(height: 6),
                const Spacer(),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _pro.price(plan.productId(_period)),
                    style: ts(26, w: w7, c: p.ink),
                  ),
                ),
                Text(
                  _period == ProPeriod.monthly
                      ? '每月'
                      : product?.pricePerMonthString == null
                      ? '每年'
                      : '每年・約 ${product!.pricePerMonthString} / 月',
                  style: ts(F.cap, c: p.sec),
                ),
                if (current) ...[
                  const SizedBox(height: 4),
                  Text(
                    '目前方案',
                    style: ts(F.cap, w: w7, c: p.accent),
                  ),
                ] else if (_trial) ...[
                  const SizedBox(height: 4),
                  Text(
                    '7 天免費試用',
                    style: ts(F.cap, w: w7, c: p.accent),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _feature(
    Palette p,
    IconData icon,
    String title,
    String? sub, {
    bool last = false,
  }) => Padding(
    padding: EdgeInsets.only(bottom: last ? 0 : 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(width: 24, child: Icon(icon, size: 20, color: p.accent)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ts(F.sub, w: w6, c: p.ink),
              ),
              if (sub != null)
                Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ts(F.cap, c: p.sec),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _link(
    Palette p,
    String label,
    VoidCallback onTap, {
    bool small = false,
  }) => Tap(
    onTap: onTap,
    child: Text(
      label,
      style: ts(small ? F.foot : F.sub, w: w6, c: p.accent),
    ),
  );
}

// MARK: 設定 › 捲字 Pro

class ProSettingsPage extends StatelessWidget {
  const ProSettingsPage({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([ProStore.shared, Cloud.shared]),
    builder: (context, _) {
      final p = Palette.of(context);
      final pro = ProStore.shared;
      final plan = pro.plan;
      final String status;
      if (pro.devUnlocked && pro.devPro) {
        status = '開發版：已解鎖所有 Pro 功能';
      } else if (plan == null) {
        status = '「我的單字」最多 1000 個，大考詞彙不計入';
      } else {
        // 訂閱、兌換和送的都是同一個日期，不一定會續訂
        final e = pro.expires;
        status =
            '${plan.blurb}${e == null ? '' : '・有效至 ${e.year}年${e.month}月${e.day}日'}';
      }
      return NavPage(
        title: '捲字 Pro',
        large: true,
        slivers: [
          Sec(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      plan?.label ?? '免費版',
                      style: ts(F.title2, w: w7, c: p.ink),
                    ),
                    const SizedBox(height: 6),
                    Text(status, style: ts(F.sub, c: p.sec)),
                  ],
                ),
              ),
            ],
          ),
          Sec(
            footer: '大考詞彙與考古題永久免費。',
            children: [
              // GOs PRO 也要能進付費牆：火星贊助者只在那裡
              RowTile(
                title: pro.devUnlocked
                    ? '查看付費牆（展示用）'
                    : switch (plan) {
                        ProPlan.gos => '贊助捲字',
                        ProPlan.juango => '升級到 GOs PRO',
                        null => '查看 Pro 方案',
                      },
                titleColor: p.accent,
                onTap: () => presentFull(context, const ProPaywall()),
              ),
              if (pro.isPro && !pro.devUnlocked)
                RowTile(
                  title: '管理訂閱',
                  titleColor: p.accent,
                  onTap: () => _open(ProStore.manage),
                ),
              if (pro.canMerge)
                RowTile(
                  title: '將此裝置的購買合併至帳號',
                  titleColor: p.accent,
                  onTap: () => unawaited(pro.offerMerge()),
                ),
            ],
          ),
        ],
      );
    },
  );
}
