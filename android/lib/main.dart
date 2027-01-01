// JuanGo Android 版的入口：載入資料、切換新手導覽和五個分頁。

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'add_tab.dart';
import 'app_update.dart';
import 'whats_new.dart';
import 'battle.dart';
import 'battle_rules.dart';
import 'cloud.dart';
import 'cloud_ai.dart';
import 'dev_log.dart';
import 'demo.dart';
import 'content_patch.dart';
import 'dictionary.dart';
import 'lesson_scan.dart';
import 'senses.dart';
import 'exam.dart';
import 'explore_tab.dart';
import 'friends.dart';
import 'home_tab.dart';
import 'pro.dart';
import 'pro_celebration.dart';
import 'profile_tab.dart';
import 'push.dart';
import 'services.dart';
import 'models.dart' show levelLabel;
import 'settings.dart';
import 'squircle.dart';
import 'store.dart';
import 'theme.dart';
import 'tour.dart';
import 'welcome.dart';
import 'widgets.dart';
import 'word_families.dart';
import 'word_translator.dart';
import 'words_tab.dart';
import 'word_quota.dart';
import 'word_report.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 只給直向，和 iOS 一樣（Android 16 起，平板和展開的折疊機系統會忽略這個設定）
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await AppSettings.shared.load();
  await readDevApp();
  runApp(const JuanGoApp());
}

class JuanGoApp extends StatefulWidget {
  const JuanGoApp({super.key});
  @override
  State<JuanGoApp> createState() => _JuanGoAppState();
}

class _JuanGoAppState extends State<JuanGoApp> {
  // 字典有 3 MB，等它載入時先顯示主題底色，不讓畫面停在白屏
  // 資料都載入後才接登入連結，同步才不會蓋到還沒讀進來的資料
  late final Future<void> _ready =
      Future.wait([
        Dict.load(),
        AppStore.shared.load(),
        ExamStore.load(),
        Cloud.shared.load(),
        SenseStore.shared.load(),
        LessonScan.load(),
        WordFamilies.load(),
      ]).then((_) {
        // 對照字與片語：本機有就用，超過 6 小時再向伺服器要（失敗沿用本機）
        SenseStore.shared.refreshIfNeeded();
        DevLog.add(
          'app',
          '開啟 · ${DevLog.deviceSummary} · ${Cloud.shared.signedIn ? '已登入' : '未登入'}',
        );
        AppStore.shared.applyContentPatch(
          ContentPatch.entries,
          reset: ContentPatch.reset,
        );
        listenForShareLinks();
        listenForInvites();
        unawaited(Push.shared.start());
        unawaited(WordTranslator.fillMissing());
        return Cloud.shared.listenForLinks();
      });

  @override
  void initState() {
    super.initState();
    WordQuota.stops.addListener(_quotaStopped);
  }

  @override
  void dispose() {
    WordQuota.stops.removeListener(_quotaStopped);
    super.dispose();
  }

  void _quotaStopped() {
    final c = appNavigator.currentContext;
    if (c != null) showQuotaFull(c);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppSettings.shared,
      builder: (context, _) => MaterialApp(
        navigatorKey: appNavigator,
        title: 'JuanGo',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: AppSettings.shared.themeMode,
        // 全 App 統一 iOS 的捲動回彈：到邊界會彈回，不出現 Android 的藍色/灰色光暈
        scrollBehavior: const JuanGoScrollBehavior(),
        builder: (context, child) {
          final dark = Theme.of(context).brightness == Brightness.dark;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value:
                (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
                    .copyWith(
                      statusBarColor: Colors.transparent,
                      systemNavigationBarColor: Colors.transparent,
                      systemNavigationBarContrastEnforced: false,
                    ),
            // 字放太大會擠壞固定高度的按鈕，所以設個上限
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: child!,
            ),
          );
        },
        home: FutureBuilder(
          future: _ready,
          builder: (context, snap) {
            final p = Palette.of(context);
            if (snap.hasError) {
              return Material(
                color: p.bg,
                child: const Center(
                  child: EmptyState(
                    '資料載入失敗',
                    icon: Icons.error_outline_rounded,
                    message: '請關閉 App 後重新開啟。',
                  ),
                ),
              );
            }
            if (snap.connectionState != ConnectionState.done)
              return ColoredBox(color: p.bg);
            return Stack(
              fit: StackFit.expand,
              children: [
                const RootView(),
                _FadeCover(color: p.bg),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// 資料載入好後，主題底色的遮罩淡出，主畫面才不會一下子跳出來
class _FadeCover extends StatefulWidget {
  const _FadeCover({required this.color});
  final Color color;
  @override
  State<_FadeCover> createState() => _FadeCoverState();
}

class _FadeCoverState extends State<_FadeCover> {
  bool _shown = true, _gone = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => mounted ? setState(() => _shown = false) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_gone) return const SizedBox.shrink();
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: _shown ? 1 : 0,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
        onEnd: () => setState(() => _gone = true),
        child: ColoredBox(color: widget.color, child: const SizedBox.expand()),
      ),
    );
  }
}

class RootView extends StatefulWidget {
  const RootView({super.key});
  @override
  State<RootView> createState() => _RootViewState();
}

class _RootViewState extends State<RootView> {
  @override
  void initState() {
    super.initState();
    Cloud.shared.addListener(_showNotice);
    WidgetsBinding.instance.addPostFrameCallback((_) => _showNotice());
  }

  @override
  void dispose() {
    Cloud.shared.removeListener(_showNotice);
    super.dispose();
  }

  /// 從信件回到 App 時，告訴使用者登入的結果
  void _showNotice() {
    final message = Cloud.shared.notice;
    if (message == null || !mounted) return;
    Cloud.shared.notice = null;
    showAlert(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final onboarded = AppSettings.shared.onboarded;
    // 開關、滑桿和輸入框都要有 Material 祖先才畫得出來
    return Material(
      color: Palette.of(context).bg,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 400),
        child: onboarded
            ? const MainTabs(key: ValueKey('tabs'))
            : const Readable(key: ValueKey('welcome'), child: WelcomeGate()),
      ),
    );
  }
}

class MainTabs extends StatefulWidget {
  const MainTabs({super.key});
  @override
  State<MainTabs> createState() => _MainTabsState();
}

class _MainTabsState extends State<MainTabs> with WidgetsBindingObserver {
  // 圖示是 iOS juango.home／cards／add／book／person 字形（assets/icons/juango_tab_*.svg，已去掉模板參考線）
  // 選取時用主題色（照 iOS 的 .tint(themeAccent)），底下是主題色淡底的膠囊
  static const _tabs = [
    ('tab_home', '主頁'),
    ('tab_cards', '探索'),
    ('tab_add', '新增'),
    ('tab_book', '字庫'),
    ('tab_person', '我的'),
  ];

  int _tab = demoOn ? 1 : 0;
  // 沒點開過的分頁先不建立，探索頁才不會一開 App 就念單字
  final _visited = <int>{demoOn ? 1 : 0};
  final _navs = List.generate(5, (_) => GlobalKey<NavigatorState>());
  // 只用來量分頁列每一顆的位置（新手導覽要亮起它），不影響外觀
  final _tabSpots = List.generate(5, (_) => GlobalKey());
  final _railSpot = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Tour.showTab = (i) {
      _navs[i].currentState?.popUntil((r) => r.isFirst);
      if (mounted && i != _tab) _select(i);
    };
    Tour.openAI = () {
      if (!mounted) return;
      unawaited(
        presentSheet(
          appNavigator.currentContext ?? context,
          (_) => const SettingsPage(openAI: true),
        ),
      );
    };
    Tour.page = (i) => _navs[i].currentContext;
    Tour.tabButton = (i) =>
        _tabSpots[i].currentContext ??
        (i == _tab ? _railSpot.currentContext : null);
    Reminders.sync();
    Cloud.shared.syncQuietly();
    WordReport.flush();
    BattleRules.refresh();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkQuota());
    Cloud.shared.addListener(_cloudChanged);
    // 有新版就提醒下載；三種視窗一個關掉才跳下一個，不疊在一起
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // ignore: use_build_context_synchronously
      BuildContext ctx() => appNavigator.currentContext ?? context;
      await WhatsNew.check(ctx);
      await AppUpdate.check(ctx);
      await ContentPatch.offer(ctx);
      _greeted = true;
      await _raiseLevel();
      await _askReminders();
      await _askCloudAI();
      await _askPasskey();
      await _celebrateBadge();
    });
    ProStore.shared.addListener(_askCloudAI);
    // 自動對戰（開發版）：一打開就進單字對戰
    unawaited(
      BattleAutoplay.read().then((_) {
        final c = appNavigator.currentContext;
        if (c == null || !c.mounted) return;
        final step = BattleAutoplay.demoStep;
        // friends：用真的帳號資料打開好友頁（截圖用）
        if (step == 'friends')
          return unawaited(pushPage(c, const FriendsPage()));
        // tiers：用示範資料打開段位詳細頁（截圖用）
        if (step == 'tiers')
          return unawaited(
            // ignore: invalid_use_of_visible_for_testing_member
            presentFull(c, TierDetailPage(model: BattleModel()..demo('home'))),
          );
        // board：用示範資料打開賽季排行（截圖用）
        if (step == 'board')
          return unawaited(
            // ignore: invalid_use_of_visible_for_testing_member
            presentFull(c, BattleBoardPage(model: BattleModel()..demo('home'))),
          );
        // ignore: invalid_use_of_visible_for_testing_member
        if (step != null)
          return unawaited(
            presentFull(c, BattlePage(model: BattleModel()..demo(step))),
          );
        if (BattleAutoplay.delay != null)
          unawaited(presentFull(c, const BattlePage()));
      }),
    );
  }

  /// 超過單字上限的提醒（30 天寬限期，不會刪字）
  void _checkQuota() {
    final c = appNavigator.currentContext;
    if (c != null) unawaited(QuotaCountdown.check(c));
  }

  /// 啟動的提醒都關掉了；之後登入或升級 Pro 才輪到問雲端 AI，視窗不疊在一起
  bool _greeted = false;

  /// 每年 8 月初單字程度提高一級，告訴使用者一聲
  Future<void> _raiseLevel() async {
    if (!_greeted || !mounted) return;
    final lv = AppSettings.shared.raiseLevelForNewYear();
    if (lv == null) return;
    await showAlert(
      appNavigator.currentContext ?? context,
      '新學年開始，單字程度已提高至${levelLabel(lv)}。如需更改，請至「設定 › 每日計畫」。',
    );
  }

  /// 通知預設開啟之前就在用、還沒問過的人：問一次
  Future<void> _askReminders() async {
    final s = AppSettings.shared;
    if (!mounted || !s.onboarded || s.reminderAsked || s.reminderOn) return;
    await showAlert(
      appNavigator.currentContext ?? context,
      '開啟通知？',
      message: '每天提醒您複習到期的單字。時間可在「設定 › 通知」調整。',
      actions: [
        AlertAction('暫不', onTap: () => s.update((x) => x.reminderAsked = true)),
        AlertAction(
          '開啟',
          bold: true,
          onTap: () => s.update((x) {
            x.reminderAsked = true;
            x.reminderOn = true;
          }),
        ),
      ],
    );
  }

  Future<void> _askCloudAI() async {
    // 付費頁或別的視窗還開著就先不問：回到 App、換分頁時會再檢查
    if (!_greeted || !mounted) return;
    if (appNavigator.currentState?.canPop() ?? true) return;
    await CloudAI.ask(() => appNavigator.currentContext ?? context);
  }

  Future<void>? _passkeyAsk;

  /// 登入後還沒有通行密鑰的人：提醒一次，之後登入就不用收信。正在問的話等同一次問完
  Future<void> _askPasskey() => _passkeyAsk ??= _offerPasskey().whenComplete(
    () => _passkeyAsk = null,
  );

  Future<void> _offerPasskey() async {
    final cloud = Cloud.shared;
    if (!_greeted || !mounted || !await cloud.shouldOfferPasskey()) return;
    final user = cloud.session?.userId;
    if (!await _quiet() || !mounted) return;
    // 等的時候可能登出，或已經自己到設定裡加了
    if (cloud.session?.userId != user || !await cloud.shouldOfferPasskey()) {
      return;
    }
    if (!mounted || (appNavigator.currentState?.canPop() ?? true)) return;
    var add = false;
    await showAlert(
      appNavigator.currentContext ?? context,
      '新增通行密鑰？',
      message: '下次可用指紋、臉部或螢幕鎖定登入，不用收驗證碼。之後也可在「設定 › 帳號」新增。',
      actions: [
        AlertAction('暫不', onTap: () => unawaited(cloud.passkeyAsked())),
        AlertAction(
          '新增',
          bold: true,
          onTap: () {
            add = true;
            unawaited(cloud.passkeyAsked());
          },
        ),
      ],
    );
    if (!add) return;
    String? message;
    try {
      if (await cloud.addPasskey()) message = '已新增通行密鑰';
    } catch (e) {
      message = '$e';
    }
    if (message == null || !mounted) return;
    await showAlert(appNavigator.currentContext ?? context, message);
  }

  /// 等到連續兩秒沒有別的視窗、App 也在前景：視窗一個關掉、下一個還沒跳出來的空檔不算。
  /// 這一頁已經不在了回 false
  Future<bool> _quiet() async {
    for (var quiet = 0; quiet < 4;) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (!mounted) return false;
      final free =
          !(appNavigator.currentState?.canPop() ?? true) &&
          (WidgetsBinding.instance.lifecycleState ??
                  AppLifecycleState.resumed) ==
              AppLifecycleState.resumed;
      quiet = free ? quiet + 1 : 0;
    }
    return true;
  }

  bool _celebrating = false;

  /// 拿到活動徽章時播一次慶祝動畫。等導覽、提醒、練習和對戰都關掉才播，不打斷人
  Future<void> _celebrateBadge() async {
    if (_celebrating || !_greeted || Cloud.shared.freshBadge == null) return;
    _celebrating = true;
    try {
      if (!await _quiet()) return;
      final k = Cloud.shared.freshBadge; // 等的時候可能登出了
      if (k == null || !mounted) return;
      unawaited(Cloud.shared.badgeCelebrated(k));
      await presentFull(
        appNavigator.currentContext ?? context,
        ProCelebrationPage(ProPurchase(ProPurchaseKind.event, badge: k)),
      );
    } finally {
      _celebrating = false;
    }
    return _celebrateBadge(); // 一次拿到兩枚就接著播
  }

  Object? _quotaKey;

  /// 帳號、方案或同步有變化時再檢查一次（在別台手機訂閱、同步進很多字）
  void _cloudChanged() {
    final cloud = Cloud.shared;
    final key = (
      cloud.signedIn,
      cloud.account != null,
      cloud.account?['plan'],
      cloud.lastSync,
      switch (cloud.freshBadge) {
        final k? => cloud.badgeKey(k),
        null => null,
      },
    );
    if (key == _quotaKey) return;
    _quotaKey = key;
    _checkQuota();
    unawaited(
      _askCloudAI().then((_) => _askPasskey()).then((_) => _celebrateBadge()),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Cloud.shared.removeListener(_cloudChanged);
    ProStore.shared.removeListener(_askCloudAI);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.resumed) {
      DevLog.add('app', state == AppLifecycleState.resumed ? '回到前景' : '到背景');
    }
    if (state == AppLifecycleState.paused) {
      AppStore.shared.flush();
      Reminders.sync();
      Cloud.shared.backgroundPush();
    } else if (state == AppLifecycleState.resumed) {
      _checkQuota();
      unawaited(
        _raiseLevel()
            .then((_) => _askCloudAI())
            .then((_) => _askPasskey())
            .then((_) => _celebrateBadge()),
      );
      WordReport.flush();
      Cloud.shared.syncQuietly();
    }
  }

  void _select(int i) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (i == _tab) {
      // 再點一次目前的分頁：先回到這個分頁的第一層，已經在第一層就捲回最上方
      final nav = _navs[i].currentState;
      if (nav != null && nav.canPop()) {
        nav.popUntil((r) => r.isFirst);
      } else {
        Tour.scrollToTop(i);
      }
      return;
    }
    Feedback2.light();
    setState(() {
      _tab = i;
      _visited.add(i);
    });
    unawaited(_askCloudAI());
  }

  Widget _page(int i) => switch (i) {
    0 => HomeTab(onFindWords: () => _select(1)),
    1 => const ExploreTab(),
    2 => const AddTab(),
    3 => const WordsTab(),
    _ => const ProfileTab(),
  };

  /// Android 的返回鍵：先退分頁裡的頁面，再回主頁，最後才離開 App
  void _back() {
    final nav = _navs[_tab].currentState;
    if (nav != null && nav.canPop()) {
      nav.pop();
    } else if (_tab != 0) {
      _select(0);
    } else {
      SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    // Material 3：窄螢幕用底部 navigation bar，寬度 600 以上改用側邊 navigation rail
    final wide = media.size.width >= 600;
    final bar = !wide && keyboard == 0;
    // 浮動分頁列蓋在內容上面：頁面底部留出列的高度、離底邊的距離和一小段空白，最後一列捲得上來，
    // 中間的內容則可以捲到列的下面（和 iOS 26 的浮動分頁列一樣）
    final content = Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: MediaQuery(
        data: media
            .removeViewInsets(removeBottom: true)
            .removePadding(removeLeft: wide, removeBottom: bar),
        child: BottomInset(
          value: keyboard > 0 ? 16 : (media.padding.bottom + 18),
          child: Readable(
            child: Stack(
              children: [
                for (final i in _visited.toList()..sort())
                  AnimatedOpacity(
                    key: ValueKey(i),
                    duration: const Duration(milliseconds: 250),
                    opacity: i == _tab ? 1 : 0,
                    child: IgnorePointer(
                      ignoring: i != _tab,
                      child: TickerMode(
                        enabled: i == _tab,
                        child: Navigator(
                          key: _navs[i],
                          onGenerateRoute: (_) => PageRouteBuilder(
                            pageBuilder: (_, _, _) => _page(i),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Material(
        color: p.bg,
        child: Row(
          children: [
            if (wide)
              NavigationRail(
                selectedIndex: _tab,
                onDestinationSelected: _select,
                labelType: NavigationRailLabelType.none,
                scrollable: true,
                destinations: [
                  for (final (name, label) in _tabs)
                    NavigationRailDestination(
                      icon: SymbolIcon(name, size: 24, color: p.sec),
                      selectedIcon: SymbolIcon(
                        name,
                        key: name == _tabs[_tab].$1 ? _railSpot : null,
                        size: 24,
                        color: p.ink,
                      ),
                      label: Text(label),
                    ),
                ],
              ),
            // key 讓轉向、折疊切換版面時，分頁裡的畫面和捲動位置留著
            Expanded(
              key: const ValueKey('body'),
              child: Column(
                children: [
                  Expanded(child: content),
                  if (bar)
                    // 自己畫的矮導航列：內容在上面置中，下面讓出手勢列
                    Container(
                      key: const ValueKey('tabbar'),
                      color: p.bg,
                      padding: EdgeInsets.only(
                        top: 6,
                        bottom: MediaQuery.of(context).padding.bottom > 6
                            ? MediaQuery.of(context).padding.bottom
                            : 6,
                      ),
                      child: SizedBox(
                        height: 53,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 17),
                          child: Row(
                            children: [
                              for (final (i, (name, label)) in _tabs.indexed)
                                Expanded(
                                  child: Semantics(
                                    button: true,
                                    selected: i == _tab,
                                    label:
                                        '$label\nTab ${i + 1} of ${_tabs.length}',
                                    excludeSemantics: true,
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => _select(i),
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Container(
                                            key: _tabSpots[i],
                                            width: 73,
                                            height: 40,
                                            alignment: Alignment.center,
                                            decoration: ShapeDecoration(
                                              color: i == _tab
                                                  ? p.accent.withValues(
                                                      alpha: .22,
                                                    )
                                                  : Colors.transparent,
                                              shape: SquircleBorder(
                                                radius: 20,
                                                side: BorderSide.none,
                                              ),
                                            ),
                                            child: SymbolIcon(
                                              name,
                                              size: 27,
                                              color: i == _tab
                                                  ? p.accent
                                                  : p.sec,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 所有可捲動的地方用 iOS 的回彈（BouncingScrollPhysics），並關掉 Android 的邊界光暈
class JuanGoScrollBehavior extends MaterialScrollBehavior {
  const JuanGoScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}
