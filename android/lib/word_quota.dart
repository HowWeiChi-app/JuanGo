import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

import 'ink.dart';
import 'cloud.dart';
import 'dev_demo.dart';
import 'models.dart';
import 'pro.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';
import 'sf_icons.dart';

/// 超過上限時的狀態：沒超過（或 Pro）、30 天寬限期內、唯讀
enum QuotaState { ok, grace, readOnly }

/// 免費版 1000 字上限。iOS 的 WordQuota.swift 用同一套規則，兩邊都用 tools/tests/單字上限案例.json 測試。
class WordQuota {
  static const limit = 1000;

  /// 到這麼多字才顯示「已用 x / 1000」
  static const showFrom = 900;
  static const fullMessage = '免費版最多 1000 個單字，升級 Pro 即無上限';

  /// 這個字佔不佔 1000 個名額：在我的單字、喜歡或自訂清單裡，而且不是大考詞彙（第 1–6 級），也不是考古題答錯加入的字
  static bool counts({
    required String cefr,
    required bool fromExam,
    required bool inMyWords,
    required bool favorite,
    required bool inList,
  }) =>
      (inMyWords || favorite || inList) &&
      !fromExam &&
      !examLevels.contains(cefr);

  /// 一批要加入的字，依序哪些可以加。wanted[i] 是第 i 個字會不會多佔一個名額；
  /// 不佔名額的字一律可以加，其他的加到名額用完為止
  static List<bool> fit(
    List<bool> wanted, {
    required int used,
    required bool unlimited,
  }) {
    if (unlimited) return [for (final _ in wanted) true];
    var room = limit - used;
    final out = <bool>[];
    for (final takes in wanted) {
      if (!takes) {
        out.add(true);
      } else {
        out.add(room > 0);
        room -= 1;
      }
    }
    return out;
  }

  /// 「已用 x / 1000」，還不用顯示時是 null
  static String? usage(int used, {required bool unlimited}) =>
      unlimited || used < showFrom ? null : '已用 $used / $limit';

  // —— 超過上限（例如 Pro 到期）：30 天寬限期，之後唯讀，不刪任何字 ——
  // 寬限期內照樣可以新增，期間提醒三次。30 天後仍超過就暫停新增會佔名額的字，
  // 原有單字照常瀏覽和複習，直到自己刪到 1000 個以內或訂閱 Pro。

  /// 開始超過後還能新增的天數
  static const graceDays = 30;

  /// 超過上限幾個
  static int over(int used) => used > limit ? used - limit : 0;

  /// 在 since 開始超過的話，哪一刻起改為唯讀
  static DateTime freezeDate(DateTime since) =>
      since.add(const Duration(days: graceDays));

  /// 30 天寬限期只給 Pro 到期的人（hadPro）；其他原因超過上限（例如匯入備份檔）直接唯讀。
  /// since 是 Pro 到期後開始超過的時間，一直留到再訂閱 Pro，刪掉再匯回來不會重新算；
  /// 還沒記下來是 null（當作剛超過）。寬限期內 daysLeft 是剩幾天（不足一天算一天），其他是 0
  static ({QuotaState state, int daysLeft}) status({
    required int used,
    required DateTime? since,
    required bool hadPro,
    required DateTime now,
    required bool unlimited,
  }) {
    if (unlimited || used <= limit) return (state: QuotaState.ok, daysLeft: 0);
    if (!hadPro) return (state: QuotaState.readOnly, daysLeft: 0);
    if (since == null) return (state: QuotaState.grace, daysLeft: graceDays);
    final left =
        (freezeDate(since).difference(now).inMicroseconds /
                Duration.microsecondsPerDay)
            .ceil();
    return left > 0
        ? (
            state: QuotaState.grace,
            daysLeft: left > graceDays ? graceDays : left,
          )
        : (state: QuotaState.readOnly, daysLeft: 0);
  }

  /// 三次提醒裡現在該第幾次：開始超過是 1、剩 7 天是 2、剩 1 天是 3
  static int warning(int daysLeft) => daysLeft <= 1
      ? 3
      : daysLeft <= 7
      ? 2
      : 1;

  /// date 是開始暫停新增的日期（「12/28」格式，和 iOS 一樣）
  static String graceMessage(String date) =>
      '$date 起超過 1000 個會暫停新增，已儲存的單字不會刪除。';

  static const overMessage =
      '所有單字均會保留，仍可瀏覽與複習，僅暫停新增；刪減至 1000 個以內或訂閱 Pro 後即可繼續新增。';

  // —— App 裡的用法 ——

  static bool countsWord(Word w) => counts(
    cefr: w.cefr,
    fromExam: w.fromExam,
    inMyWords: w.inMyWords,
    favorite: w.favorite,
    inList: w.lists.isNotEmpty,
  );

  static bool get unlimited => ProStore.shared.has(ProFeature.words);

  /// 開發者選項的示範：當作 1234 個字
  static ({QuotaState state, int daysLeft})? get demo =>
      devOn(DevSwitch.limitGrace)
      ? (state: QuotaState.grace, daysLeft: 7)
      : devOn(DevSwitch.limitPaused)
      ? (state: QuotaState.readOnly, daysLeft: 0)
      : null;

  static int used([Iterable<Word>? words]) =>
      (words ?? AppStore.shared.words).where(countsWord).length;

  /// 這支手機現在的狀態
  static ({QuotaState state, int daysLeft}) current([int? usedNow]) => status(
    used: usedNow ?? used(),
    since: AppStore.shared.overSince,
    hadPro: AppStore.shared.hadPro,
    now: DateTime.now(),
    unlimited: unlimited,
  );

  /// 新增不受限制：Pro，或超過上限但還在 30 天內
  static bool isOpen([int? usedNow]) =>
      unlimited || current(usedNow).state == QuotaState.grace;

  static bool get hasRoom {
    if (unlimited) return true;
    final n = used();
    return n < limit || isOpen(n);
  }

  /// 寬限期結束的日期（顯示用，「12/28」）
  static String get freezeDay {
    final d = freezeDate(AppStore.shared.overSince ?? DateTime.now());
    return '${d.month}/${d.day}';
  }

  static bool _wouldCount(String cefr, bool fromExam) => counts(
    cefr: cefr,
    fromExam: fromExam,
    inMyWords: true,
    favorite: false,
    inList: false,
  );

  /// 把這個字存進我的單字（myWords）或清單，會不會多佔一個名額
  static bool takesPlace(
    DictEntry e,
    Word? existing, {
    required bool myWords,
    required bool toList,
  }) {
    if (!myWords && !toList) return false;
    if (existing != null) {
      return !countsWord(existing) &&
          _wouldCount(existing.cefr, existing.fromExam);
    }
    return _wouldCount(e.lv, false);
  }

  /// 這批字裡還能加入的，依原本順序
  static List<DictEntry> admitted(
    List<DictEntry> entries, {
    bool myWords = true,
    bool toList = false,
  }) {
    final n = used();
    if (isOpen(n)) return entries;
    final seen = <String>{};
    final wanted = [
      for (final e in entries)
        seen.add(e.w.toLowerCase()) &&
            takesPlace(
              e,
              AppStore.shared.word(e.w),
              myWords: myWords,
              toList: toList,
            ),
    ];
    final ok = fit(wanted, used: n, unlimited: false);
    return [
      for (final (i, e) in entries.indexed)
        if (ok[i]) e,
    ];
  }

  /// 已經存在的字要放進我的單字、喜歡或清單：沒有名額時回傳 false，並跳出上限提示
  static bool admit(Word w) {
    if (countsWord(w) || !_wouldCount(w.cefr, w.fromExam) || hasRoom) {
      return true;
    }
    stopped();
    return false;
  }

  /// 加字被上限擋下時加一，App 最外層聽到就跳出提示
  static final stops = ValueNotifier<int>(0);
  static bool _quiet = false;

  static void stopped() {
    if (!_quiet) stops.value += 1;
  }

  /// 使用者已經同意「只加入前 N 個」，加的時候不要再跳一次提示
  static void quietly(void Function() body) {
    _quiet = true;
    try {
      body();
    } finally {
      _quiet = false;
    }
  }
}

/// App 最外層的 Navigator，加字被擋下時從這裡跳出提示（不管現在開著哪個頁面或面板）
final appNavigator = GlobalKey<NavigatorState>();

/// 「單字已達上限」：照 iOS 的 QuotaFullCard，250 高的面板，可以直接打開付費牆
Future<void> showQuotaFull(BuildContext c) =>
    presentSheet(c, (_) => const _QuotaFullCard(), height: 250);

class _QuotaFullCard extends StatelessWidget {
  const _QuotaFullCard();

  /// 付費牆關掉後，買到 Pro 的話連這個面板一起收起來
  static Future<void> _upgrade(BuildContext context) async {
    await presentFull(context, const ProPaywall());
    if (ProStore.shared.isPro && context.mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
      child: Column(
        children: [
          Icon(SFIcons.trayFullFill, size: 30, color: p.accent),
          const SizedBox(height: 14),
          Text(
            '單字已達上限',
            style: ts(F.headline, w: w6, c: p.ink),
          ),
          const SizedBox(height: 8),
          Text(
            WordQuota.fullMessage,
            textAlign: TextAlign.center,
            style: ts(F.sub, c: p.sec),
          ),
          const SizedBox(height: 18),
          PillButton(
            label: '升級 Pro',
            onTap: () => unawaited(_upgrade(context)),
          ),
          const SizedBox(height: 6),
          Tap(
            onTap: () => Navigator.of(context).pop(),
            child: SizedBox(
              height: 44,
              child: Center(
                child: Text(
                  '好',
                  style: ts(F.sub, w: w6, c: p.accent),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 一次加一批字之前先檢查：全部放得下就直接加；一個都放不下就跳上限提示；
/// 只放得下一部分就先問「只能加入前 N 個」，使用者同意才加
void addWithinQuota(
  BuildContext c,
  List<DictEntry> entries,
  void Function() add, {
  bool toList = false,
}) {
  final fits = WordQuota.admitted(entries, toList: toList).length;
  if (fits == entries.length) return add();
  if (fits == 0) return WordQuota.stopped();
  confirmAction(
    c,
    '僅能加入前 $fits 個',
    message: WordQuota.fullMessage,
    label: '加入 $fits 個',
    destructive: false,
    onConfirm: () => WordQuota.quietly(add),
  );
}

/// 舊版「超過上限 30 天後刪字」的倒數紀錄。現在不刪字了，只為了讀得懂舊的設定檔和備份；
/// 打開 App 時會清掉
class Countdown {
  const Countdown({
    this.overSince,
    this.deleteOn,
    this.lastStart,
    this.shown7 = false,
    this.shown1 = false,
  });
  final int? overSince, deleteOn, lastStart;
  final bool shown7, shown1;

  bool get isEmpty =>
      overSince == null && deleteOn == null && lastStart == null;

  factory Countdown.fromJson(Map<String, dynamic> j) => Countdown(
    overSince: j['overSince'] as int?,
    deleteOn: j['deleteOn'] as int?,
    lastStart: j['lastStart'] as int?,
    shown7: j['shown7'] as bool? ?? false,
    shown1: j['shown1'] as bool? ?? false,
  );

  Map<String, dynamic> toJson() => {
    if (overSince != null) 'overSince': overSince,
    if (deleteOn != null) 'deleteOn': deleteOn,
    if (lastStart != null) 'lastStart': lastStart,
    if (shown7) 'shown7': true,
    if (shown1) 'shown1': true,
  };

  @override
  bool operator ==(Object other) =>
      other is Countdown && other.toJson().toString() == toJson().toString();
  @override
  int get hashCode => toJson().toString().hashCode;
  @override
  String toString() => toJson().toString();
}

/// 打開 App、回到 App、帳號或同步有變化時呼叫：記下什麼時候開始超過上限、
/// 和伺服器對時間（登入時，supabase/24_單字上限提醒.sql 會寄同樣三次 Email），該提醒就跳出來。
/// 不會刪字，順便清掉舊版留下的刪字倒數
class QuotaCountdown {
  static bool _busy = false;

  static Future<void> check([BuildContext? c]) async {
    if (_busy) return;
    _busy = true;
    try {
      await _check(c);
    } finally {
      _busy = false;
    }
  }

  static Future<void> _check(BuildContext? c) async {
    final s = AppStore.shared;
    if (!s.countdown.isEmpty) {
      s.countdown = const Countdown();
      s.save();
    }
    final cloud = Cloud.shared;
    var used = WordQuota.used();
    if (WordQuota.unlimited) {
      // Pro：下次到期重新算 30 天
      final noted = s.overSince != null;
      if (noted || !s.hadPro || s.quotaWarned > 0) {
        s.overSince = null;
        s.hadPro = true;
        s.quotaWarned = 0;
        s.save();
      }
      if (noted && cloud.signedIn) await cloud.reportQuota(0, null);
      return;
    }
    if (used <= WordQuota.limit) {
      // 回到上限內：停止寄信，開始時間留著
      if (s.overSince != null && cloud.signedIn) {
        await cloud.reportQuota(used, s.overSince);
      }
      return;
    }
    if (s.hadPro && s.overSince == null) {
      s.overSince = DateTime.now();
      s.save();
    }
    // 帳號資訊還沒回來之前，不知道有沒有在別台手機訂閱 Pro
    if (cloud.signedIn && cloud.account == null) return;
    if (cloud.signedIn) {
      final server = await cloud.reportQuota(used, s.overSince);
      if (server != null && (server != s.overSince || !s.hadPro)) {
        s.overSince = server;
        s.hadPro = true;
        s.save();
      }
    }
    used = WordQuota.used();
    final now = WordQuota.current(used);
    if (now.state != QuotaState.grace) return;
    final stage = WordQuota.warning(now.daysLeft);
    if (stage <= s.quotaWarned || c == null || !c.mounted) return;
    var upgrade = false;
    await showAlert(
      c,
      '單字超過上限 ${WordQuota.over(used)} 個',
      message:
          '還有 ${now.daysLeft} 天。${WordQuota.graceMessage(WordQuota.freezeDay)}',
      actions: [
        AlertAction('升級 Pro', bold: true, onTap: () => upgrade = true),
        const AlertAction('我知道了'),
      ],
    );
    s.quotaWarned = stage;
    s.save();
    if (upgrade && c.mounted) unawaited(presentFull(c, const ProPaywall()));
  }
}

/// 超過上限時，主頁和「我的單字」頂端的說明
class QuotaBanner extends StatelessWidget {
  const QuotaBanner({super.key});

  static bool get showing =>
      WordQuota.demo != null ||
      !WordQuota.unlimited && WordQuota.used() > WordQuota.limit;

  @override
  Widget build(BuildContext context) {
    if (!showing) return const SizedBox.shrink();
    final used = WordQuota.demo != null ? 1234 : WordQuota.used();
    final over = WordQuota.over(used);
    final now = WordQuota.demo ?? WordQuota.current(used);
    final grace = now.state == QuotaState.grace;
    final p = Palette.of(context);
    return Tap(
      onTap: () => presentFull(context, const QuotaOverPage()),
      card: (shift) => Container(
        padding: const EdgeInsets.all(14),
        decoration: inkDecoration(
          p,
          shift: shift,
          fill: p.hsnuMagentaFill,
          radius: Radii.section,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              grace ? CupertinoIcons.hourglass : SFIcons.lockFill,
              color: p.hsnuMagenta,
              size: 24,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    grace
                        ? '單字超過上限 $over 個，還有 ${now.daysLeft} 天'
                        : '單字超過上限 $over 個，暫停新增',
                    style: ts(F.sub, w: w7, c: p.ink),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    grace
                        ? WordQuota.graceMessage(WordQuota.freezeDay)
                        : WordQuota.overMessage,
                    style: ts(F.foot, c: p.sec),
                  ),
                ],
              ),
            ),
            Icon(SFIcons.chevronRight, color: p.ter, size: 13),
          ],
        ),
      ),
    );
  }
}

/// 超過上限的說明和兩個選擇：訂閱 Pro、自己刪字
class QuotaOverPage extends StatefulWidget {
  const QuotaOverPage({super.key});
  @override
  State<QuotaOverPage> createState() => _QuotaOverPageState();
}

class _QuotaOverPageState extends State<QuotaOverPage> {
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final used = WordQuota.demo != null ? 1234 : WordQuota.used();
    final readOnly =
        (WordQuota.demo ?? WordQuota.current(used)).state ==
        QuotaState.readOnly;
    final note = readOnly
        ? WordQuota.overMessage
        : WordQuota.graceMessage(WordQuota.freezeDay);
    return NavPage(
      title: '單字超過上限',
      // iOS 是右上角的「完成」，沒有返回鈕
      actions: [
        BarIcon(
          icon: SFIcons.checkmark,
          label: '完成',
          color: p.accent,
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
      slivers: [
        Sec(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '免費版的「我的單字」最多 ${WordQuota.limit} 個，不含大考詞彙和考古題。您目前有 $used 個。',
                    style: ts(F.sub, c: p.ink),
                  ),
                  const SizedBox(height: 8),
                  Text(note, style: ts(F.sub, c: p.sec)),
                ],
              ),
            ),
          ],
        ),
        Sec(
          header: '您可以',
          footer: '亦可將「我的單字」刪減至 ${WordQuota.limit} 個以內。',
          children: [
            RowTile(
              leading: Icon(SFIcons.crownFill, color: p.accent),
              title: '訂閱 Pro，不限數量',
              titleColor: p.accent,
              onTap: () async {
                final nav = Navigator.of(context);
                await presentFull(context, const ProPaywall());
                // 買到 Pro 就收起來（iOS 的 sheet onDismiss）
                if (WordQuota.unlimited) {
                  nav.pop();
                  return;
                }
                if (mounted) setState(() {});
              },
            ),
          ],
        ),
      ],
    );
  }
}
