// 我的：連續天數、統計、日曆、成就，以及設定。排版照 iOS 版 ProfileTab。

import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'ink.dart';
import 'about_page.dart';
import 'achievement_share.dart';
import 'account_page.dart';
import 'advanced_stats.dart';
import 'badges.dart';
import 'battle.dart';
import 'friends.dart';
import 'cloud.dart';
import 'dev_demo.dart';
import 'dictionary.dart';
import 'models.dart';
import 'onboarding.dart';
import 'pro.dart';
import 'push.dart';
import 'services.dart';
import 'settings.dart';
import 'sheets.dart';
import 'store.dart';
import 'theme.dart';
import 'tour.dart';
import 'widgets.dart';
import 'word_quota.dart';
import 'textbook_pages.dart' show proLock;
import 'words_tab.dart';
import 'word_report.dart';
import 'squircle.dart';
import 'cloud_ai.dart';
import 'sf_icons.dart';

AppStore get _store => AppStore.shared;
AppSettings get _settings => AppSettings.shared;

/// iOS 的時間列格式：中文時段＋12 小時制，例如「晚上 8:00」
String _zhTime(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  final period = h < 6
      ? '凌晨'
      : h < 12
      ? '上午'
      : h == 12
      ? '中午'
      : h < 18
      ? '下午'
      : '晚上';
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$period $h12:${m.toString().padLeft(2, '0')}';
}

/// 字體選項，編號和 iOS（main110 的 FontOrder）相同：1 手札、4 圓體
const fontOptions = [(0, '系統'), (1, '手札'), (2, '襯線'), (3, '等寬'), (4, '圓體')];
const appearanceOptions = [(0, '跟隨系統'), (1, '淺色'), (2, '深色')];

/// 日曆、成就、熟練階梯三張卡片的內距（Sec 本身上下還有 4，合起來是 iOS 的 14）
const profileCardPadding = EdgeInsets.fromLTRB(16, 10, 16, 10);

class ProfileTab extends StatefulWidget {
  const ProfileTab({super.key});
  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  DateTime? _selected;

  Widget _streakCard(Palette p, Stats s) => Padding(
    padding: const EdgeInsets.all(16),
    child: Row(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: inkDecoration(
            p,
            fill: Color.alphaBlend(p.accent.withValues(alpha: .12), p.card),
            radius: Radii.lg,
          ),
          child: Flame(size: 40, color: p.accent),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text('${s.streak}', style: ts(40, w: w7, h: 1.1)),
                  const SizedBox(width: 4),
                  Text('天連續學習', style: ts(F.headline, w: w6)),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                s.studiedToday > 0 ? '今日練習已完成。' : '今日尚未練習，請維持連續紀錄。',
                style: ts(F.sub, c: p.sec),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _statRow(Palette p, String title, int n, Widget icon) => RowTile(
    leading: icon,
    title: title,
    trailing: Text(
      '$n',
      style: ts(F.body, w: w6, c: p.sec),
    ),
  );

  Widget _calendar(BuildContext context, Palette p, Stats s) {
    final today = startOfDay(DateTime.now());
    final weekStart = addDays(today, -(today.weekday - 1));
    final first = addDays(weekStart, -28);
    final days = [for (var i = 0; i < 35; i++) addDays(first, i)];
    final counts = days.map(s.count).toList();
    final top = max(1, counts.reduce(max));
    final chosen = _selected ?? today;
    final n = s.count(chosen);
    return Padding(
      padding: profileCardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('學習日曆', style: ts(F.headline, w: w7)),
              ),
              Text(
                '近 5 週・${counts.where((c) => c > 0).length} 天有練習',
                style: ts(F.cap, w: w6, c: p.sec),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final (i, d) in weekdayNames.indexed) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Center(
                    child: Text(
                      d,
                      style: ts(F.cap2, w: w7, c: p.sec),
                    ),
                  ),
                ),
              ],
            ],
          ),
          for (var week = 0; week < 5; week++) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                for (var wd = 0; wd < 7; wd++) ...[
                  if (wd > 0) const SizedBox(width: 6),
                  Expanded(
                    child: _dayCell(
                      p,
                      days[week * 7 + wd],
                      counts[week * 7 + wd],
                      top,
                      today,
                      chosen,
                    ),
                  ),
                ],
              ],
            ),
          ],
          const SizedBox(height: 12),
          Tap(
            dim: false,
            onTap: n == 0
                ? null
                : () => showHistory(
                    context,
                    _store.logs.reversed
                        .where((l) => sameDay(l.date, chosen))
                        .toList(),
                  ),
            child: Row(
              children: [
                Expanded(child: Text(monthDayWeek(chosen), style: ts(F.sub))),
                Text('練習 $n 個單字', style: ts(F.sub, w: w7)),
                if (n > 0) Icon(SFIcons.chevronRight, size: 17, color: p.ter),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _dayCell(
    Palette p,
    DateTime d,
    int n,
    int top,
    DateTime today,
    DateTime chosen,
  ) {
    final future = d.isAfter(today);
    final strong = n > 0 && n / top > .4;
    final selected = sameDay(d, chosen);
    return Tap(
      dim: false,
      label: '${monthDay(d)}，${n == 0 ? '沒有練習' : '練了 $n 個字'}',
      onTap: future ? null : () => setState(() => _selected = d),
      child: AspectRatio(
        aspectRatio: 1,
        child: Container(
          alignment: Alignment.center,
          decoration: ShapeDecoration(
            color: future
                ? Colors.transparent
                : (n == 0
                      ? p.sec.withValues(alpha: .10)
                      : p.accent.withValues(alpha: .25 + .75 * n / top)),
            shape: SquircleBorder(
              radius: Radii.sm,
              side: BorderSide(
                color: selected
                    ? p.ink
                    : (future
                          ? p.sec.withValues(alpha: .25)
                          : Colors.transparent),
                width: 1.5,
              ),
            ),
          ),
          child: Text(
            '${d.day}日',
            style: ts(10, w: w6, c: strong ? p.onAccent : p.sec),
          ),
        ),
      ),
    );
  }

  Widget _badges(Palette p, Stats s) => Padding(
    // 標題列有 32 高的按鈕，上面少留 5，標題才和另外兩張卡片同高
    padding: const EdgeInsets.only(top: 5, bottom: 10),
    child: BadgeShelf(
      stats: s,
      share: Tap(
        label: '分享到 Instagram 限時動態',
        onTap: () => shareAchievementToStory(context, s),
        child: SizedBox.square(
          dimension: 32,
          child: Icon(SFIcons.squareArrowUp, size: 20, color: p.accent),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ListenableBuilder(
      // 買完 Pro 或贊助，鎖頭和徽章要馬上換
      listenable: Listenable.merge([appData, ProStore.shared]),
      builder: (context, _) {
        final s = _store.stats;
        return LargePage(
          title: '我的',
          actions: [
            TourSpot(
              'ai',
              child: BarIcon(
                icon: SFIcons.sliderHorizontal3,
                label: '設定',
                color: p.accent,
                onTap: () => presentSheet(context, (_) => const SettingsPage()),
              ),
            ),
          ],
          slivers: [
            Sec(children: [_streakCard(p, s)]),
            Sec(
              header: '統計',
              children: [
                _statRow(
                  p,
                  '今天練習',
                  s.studiedToday,
                  Icon(SFIcons.checklist, size: 22, color: p.accent),
                ),
                _statRow(
                  p,
                  '學過的字',
                  s.learnedTotal,
                  Icon(SFIcons.bookPages, size: 22, color: p.accent),
                ),
                _statRow(
                  p,
                  '精通',
                  s.masteredTotal,
                  SymbolIcon('crown', size: 22, color: p.accent),
                ),
                _statRow(
                  p,
                  '待複習',
                  s.dueCount,
                  Icon(SFIcons.arrow2Circlepath, size: 22, color: p.accent),
                ),
                // 每週報告、常錯字、涵蓋率：捲字 Pro 的功能，免費版點了開付費頁
                RowTile(
                  leading: Icon(SFIcons.chartBar, size: 22, color: p.accent),
                  title: '進階統計',
                  trailing: proLock(p, ProFeature.stats),
                  chevron: true,
                  onTap: () => ProStore.shared.has(ProFeature.stats)
                      ? pushPage(context, const AdvancedStatsPage())
                      : presentFull(context, const ProPaywall()),
                ),
              ],
            ),
            Sec(children: [_calendar(context, p, s)]),
            Sec(children: [_badges(p, s)]),
            Sec(
              children: [
                Padding(
                  padding: profileCardPadding,
                  child: MasteryLadder(distribution: s.distribution),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

// MARK: 設定

/// 設定是底部頁面，裡面有自己的頁面堆疊；Android 返回鍵先退回上一層設定
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, this.openAI = false});

  /// 打開後直接進「AI 功能」（新手導覽最後一步）
  final bool openAI;
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _nav = GlobalKey<NavigatorState>();
  // 只能建立一次：每次重畫都換新的話，頁面層數會被算錯
  late final _observer = _DepthObserver((depth) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _nested != (depth > 1)) {
        setState(() => _nested = depth > 1);
      }
    });
  });
  bool _nested = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // 打開設定、或從系統設定回來時，看一下通知有沒有被關掉
    _lifecycle = AppLifecycleListener(
      onResume: () => unawaited(Reminders.checkPermission()),
    );
    unawaited(Reminders.checkPermission());
    if (widget.openAI) {
      // 等設定頁滑上來再進去，使用者才看得出這一頁在設定裡
      Future.delayed(const Duration(milliseconds: 450), () {
        final c = _nav.currentState?.context;
        if (mounted && c != null && c.mounted && !_nested) {
          _nav.currentState!.push(
            MaterialPageRoute<void>(
              builder: (_) => const _SettingsRoot()._aiPage(),
            ),
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_nested,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _nav.currentState?.maybePop();
      },
      child: Navigator(
        key: _nav,
        observers: [_observer],
        onGenerateRoute: (_) =>
            PageRouteBuilder(pageBuilder: (_, _, _) => const _SettingsRoot()),
      ),
    );
  }
}

class _DepthObserver extends NavigatorObserver {
  _DepthObserver(this.onChange);
  final ValueChanged<int> onChange;
  int _depth = 0;
  void _set(int d) {
    _depth = d;
    onChange(_depth);
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previous) =>
      _set(_depth + 1);
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previous) =>
      _set(_depth - 1);
}

void _closeSettings(BuildContext c) =>
    Navigator.of(c, rootNavigator: true).pop();

class _SubPage extends StatelessWidget {
  const _SubPage(this.title, this.slivers);
  final String title;
  final List<Widget> Function(Palette) slivers;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([appData, Reminders.denied, Push.shared]),
    builder: (context, _) => NavPage(
      title: title,
      large: true,
      slivers: slivers(Palette.of(context)),
    ),
  );
}

class _SettingsRoot extends StatelessWidget {
  const _SettingsRoot();

  Widget _row(
    BuildContext c,
    Palette p,
    IconData icon,
    String title,
    String sub,
    Widget Function() page,
  ) => RowTile(
    leading: Container(
      width: 30,
      height: 30,
      decoration: inkDecoration(p, fill: p.accent, radius: Radii.sm),
      child: Icon(icon, size: 17, color: p.onAccent),
    ),
    leadingWidth: 30,
    titleWidget: Text(title, style: ts(F.headline, w: w6)),
    subtitle: sub,
    chevron: true,
    onTap: () => pushPage(c, page()),
  );

  void _pickReminder(BuildContext c) => showTimeWheel(
    c,
    _settings.reminderMinutes,
    (m) => _settings.update((x) => x.reminderMinutes = m),
  );

  /// 考前倒數的今日計畫；沒開倒數或考試日已過是 null
  ExamPlan? _examPlan() =>
      ExamPlan.of(_settings, _store.words, _store.stats.newToday);

  String _countdownNote(ExamPlan plan) {
    final why = plan.reviewOnly
        ? '考前兩週僅複習，不新增單字。'
        : plan.perDay == 0
        ? '目標單字均已學習，不再新增。'
        : plan.capped
        ? '時間較緊迫，暫以每日上限 100 個安排。'
        : '';
    return '$why由考前倒數自動決定。';
  }

  Widget _goalPage() => _SubPage('每日計畫', (p) {
    final s = _settings;
    final plan = _examPlan();
    return [
      Sec(
        header: '考前倒數',
        footer: '自動計算每天的新字量，不足時將從大考詞彙補入「我的單字」。',
        children: [
          SwitchRow(
            title: '考前倒數',
            value: s.examOn,
            onChanged: (v) => s.update((x) => x.examOn = v),
          ),
          if (s.examOn) ...[
            Builder(
              builder: (c) => RowTile(
                title: '考試',
                value: s.examName,
                chevron: true,
                onTap: () => showAppMenu(c, [
                  for (final n in ExamPlan.names)
                    MenuEntry(
                      n,
                      checked: n == s.examName,
                      onTap: () => s.update((x) => x.examName = n),
                    ),
                ]),
              ),
            ),
            Builder(
              builder: (c) => RowTile(
                title: '考試日期',
                value: '${s.examDate.year}年${monthDay(s.examDate)}',
                chevron: true,
                onTap: () => showDateWheel(
                  c,
                  '考試日期',
                  s.examDate,
                  (d) => s.update((x) => x.examDate = d),
                ),
              ),
            ),
            Builder(
              builder: (c) => RowTile(
                title: '要學完',
                value: '大考第 1–${s.examTop} 級',
                chevron: true,
                onTap: () => showAppMenu(c, [
                  for (final t in const [2, 4, 6])
                    MenuEntry(
                      '大考第 1–$t 級',
                      checked: t == s.examTop,
                      onTap: () => s.update((x) => x.examTop = t),
                    ),
                ]),
              ),
            ),
          ],
        ],
      ),
      Sec(
        header: '每日新字',
        footer: plan != null
            ? _countdownNote(plan)
            : (s.examOn ? '考試日期已過。' : null),
        children: [
          if (plan != null)
            RowTile(title: '${plan.perDay} 個 / 天')
          else
            RowTile(
              title: '${s.dailyGoal} 個 / 天',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleBtn(
                    icon: SFIcons.minus,
                    label: '減少',
                    size: 34,
                    onTap: s.dailyGoal > 1
                        ? () => s.update((x) => x.dailyGoal -= 1)
                        : null,
                  ),
                  const SizedBox(width: 8),
                  CircleBtn(
                    icon: SFIcons.plus,
                    label: '增加',
                    size: 34,
                    onTap: s.dailyGoal < 100
                        ? () => s.update((x) => x.dailyGoal += 1)
                        : null,
                  ),
                ],
              ),
            ),
        ],
      ),
      Sec(
        header: '單字程度',
        footer: '每年 8 月初自動提高一級，最高第 6 級。',
        children: [
          for (final lv in examLevels)
            RowTile(
              title: '${levelLabel(lv)}・${LevelTest.blurb(lv)}',
              trailing: s.level == lv
                  ? Icon(SFIcons.checkmark, size: 20, color: p.accent)
                  : null,
              onTap: () => s.update((x) => x.level = lv),
            ),
        ],
      ),
    ];
  });

  Widget _soundPage() => _SubPage('發音與震動', (p) {
    final s = _settings;
    return [
      Sec(
        header: '自動發音',
        children: [
          SwitchRow(
            title: '練習與探索時自動朗讀',
            value: s.autoSpeak,
            onChanged: (v) => s.update((x) => x.muted = !v),
          ),
          SwitchRow(
            title: '開啟單字詳情時自動朗讀',
            value: s.detailAutoSpeak,
            onChanged: (v) => s.update((x) => x.detailAutoSpeak = v),
          ),
        ],
      ),
      Sec(
        header: '發音速度',
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Row(
              children: [
                Icon(SFIcons.tortoise, size: 22, color: p.sec),
                const SizedBox(width: 8),
                Expanded(
                  // 照 iOS：白色圓鈕、主題色軌道
                  child: SliderTheme(
                    data: SliderThemeData(
                      thumbColor: Colors.white,
                      activeTrackColor: p.accent,
                      inactiveTrackColor: p.sec.withValues(alpha: .25),
                      overlayColor: Colors.transparent,
                    ),
                    child: Slider(
                      value: s.speechRate.clamp(.3, .6),
                      min: .3,
                      max: .6,
                      onChanged: (v) => s.update((x) => x.speechRate = v),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(SFIcons.hare, size: 22, color: p.sec),
              ],
            ),
          ),
          RowTile(
            title: '試聽',
            titleColor: p.accent,
            onTap: () => Speech.say('resilient'),
          ),
        ],
      ),
      Sec(
        children: [
          SwitchRow(
            title: '震動回饋',
            value: s.haptics,
            onChanged: (v) => s.update((x) => x.haptics = v),
          ),
        ],
      ),
    ];
  });

  // 照 iOS 的 AI 翻譯設定：開關、優先使用哪個、雲端 AI（Pro）和它的額度。Android 沒有自訂 API 和裝置端模型
  Widget _aiPage() => _SubPage('AI 功能', (p) {
    final s = _settings;
    return [
      Sec(
        header: '翻譯',
        footer: !s.aiTranslate
            ? '關閉後，字典未收錄的單字需自行填寫意思。'
            : CloudAI.available
            ? '無法使用所選的翻譯時，自動改用另一種。'
            : '字典未收錄的單字以 AI 翻譯。',
        children: [
          SwitchRow(
            title: 'AI 翻譯',
            value: s.aiTranslate,
            onChanged: (v) => s.update((x) => x.aiTranslate = v),
          ),
          if (s.aiTranslate && CloudAI.available)
            MenuBtn(
              label: '優先使用',
              entries: () => [
                for (final cloud in const [true, false])
                  MenuEntry(
                    CloudAI.sourceName(cloud),
                    checked: CloudAI.cloudFirst == cloud,
                    onTap: () =>
                        s.update((x) => x.aiFirst = cloud ? 'cloud' : 'device'),
                  ),
              ],
              child: RowTile(
                title: '優先使用',
                value: CloudAI.translatorName,
                trailing: Icon(SFIcons.chevronUpDown, size: 17, color: p.sec),
              ),
            )
          else if (s.aiTranslate)
            RowTile(title: '目前使用', value: CloudAI.translatorName),
        ],
      ),
      if (ProStore.shared.has(ProFeature.cloudAI)) const CloudAISection(),
    ];
  });

  Widget _displayPage() => _SubPage('顯示內容', (p) {
    final s = _settings;
    return [
      Sec(
        children: [
          SwitchRow(
            title: '顯示例句翻譯',
            value: s.showTranslation,
            onChanged: (v) => s.update((x) => x.showTranslation = v),
          ),
          SwitchRow(
            title: '清單顯示中文意思',
            value: s.listShowMeaning,
            onChanged: (v) => s.update((x) => x.listShowMeaning = v),
          ),
          SwitchRow(
            title: '單字卡顯示音標',
            value: s.exploreShowIPA,
            onChanged: (v) => s.update((x) => x.exploreShowIPA = v),
          ),
        ],
      ),
    ];
  });

  String _displaySummary(AppSettings s) {
    final on = [
      if (s.showTranslation) '例句翻譯',
      if (s.listShowMeaning) '中文意思',
      if (s.exploreShowIPA) '音標',
    ];
    return on.isEmpty ? '全部隱藏' : '顯示${on.join('、')}';
  }

  Future<void> _openNotificationSettings(BuildContext c) async {
    if (await Reminders.openSettings() || !c.mounted) return;
    showAlert(c, '無法開啟系統設定', message: '請至系統「設定 › 應用程式 › 捲字 › 通知」開啟。');
  }

  // 每日提醒、公告通知。「開啟系統設定」只出現一次，放在第一個需要它的區塊
  Widget _reminderPage() => _SubPage('通知', (p) {
    final push = Push.shared;
    final noNews = push.on && Reminders.denied.value;
    final s = _settings;
    final blocked = s.reminderOn && Reminders.denied.value;
    final systemSettings = Builder(
      builder: (c) => RowTile(
        title: '開啟系統設定',
        titleColor: p.accent,
        onTap: () => _openNotificationSettings(c),
      ),
    );
    return [
      Sec(
        footer: blocked ? '通知未開啟，將無法收到提醒。' : null,
        children: [
          SwitchRow(
            title: '每日提醒',
            value: s.reminderOn,
            onChanged: (v) => s.update((x) => x.reminderOn = v),
          ),
          if (s.reminderOn)
            Builder(
              builder: (c) => RowTile(
                title: '提醒時間',
                // 照 iOS：時間列用中文時段，例如「晚上 8:00」
                value: _zhTime(s.reminderMinutes),
                chevron: true,
                onTap: () => _pickReminder(c),
              ),
            ),
          if (blocked) systemSettings,
        ],
      ),
      if (push.available)
        Sec(
          footer: noNews ? '通知未開啟，將無法收到公告。' : '新功能、活動與服務異動時通知您。',
          children: [
            SwitchRow(
              title: '公告通知',
              value: push.on,
              onChanged: (v) => unawaited(push.set(v)),
            ),
            if (noNews && !blocked) systemSettings,
          ],
        ),
    ];
  });

  Future<void> _export(BuildContext c) async {
    try {
      await shareJson(_store.fullBackup());
    } catch (e) {
      if (c.mounted) showAlert(c, '匯出失敗：$e');
    }
  }

  Future<void> _restore(BuildContext c) async {
    try {
      final file = await pickTextFile(extensions: const ['json']);
      if (file == null || !c.mounted) return;
      await confirmImport(
        c,
        AppStore.parseFile(file.$2),
        (r) => showAlert(c, '還原完成：$r'),
      );
    } on FormatException catch (e) {
      if (c.mounted) showAlert(c, e.message);
    } catch (_) {
      if (c.mounted) showAlert(c, '無法讀取此檔案');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([appData, Cloud.shared, Reminders.denied]),
      builder: (context, _) {
        final p = Palette.of(context);
        final s = _settings;
        final account = Cloud.shared.session;
        final plan = _examPlan();
        final fontName = fontOptions
            .firstWhere(
              (f) => f.$1 == s.fontStyle,
              orElse: () => fontOptions.first,
            )
            .$2;
        // 照 iOS：大標題靠左，右上角是勾勾圓鈕（完成）
        return LargePage(
          title: '設定',
          // 設定是 sheet：離頂邊 16，和右邊的 16 一樣，圓鈕四周才等距
          topInset: 16,
          actions: [
            BarIcon(
              icon: SFIcons.checkmark,
              label: '完成',
              color: p.accent,
              onTap: () => _closeSettings(context),
            ),
          ],
          slivers: [
            if (ProStore.shared.devUnlocked)
              Sec(
                children: [
                  _row(
                    context,
                    p,
                    SFIcons.wrench,
                    '開發者選項',
                    '測試開關、Log 與回報問題',
                    () => const DevOptionsPage(),
                  ),
                ],
              ),
            Sec(
              header: '帳號',
              children: [
                _row(
                  context,
                  p,
                  SFIcons.personCircleFill,
                  '帳號',
                  account == null ? '登入後可使用雲端備份與單字對戰' : '已登入 ${account.email}',
                  () => const AccountPage(),
                ),
                _row(
                  context,
                  p,
                  SFIcons.sparkles,
                  '捲字 Pro',
                  ProStore.shared.plan == null
                      ? '免費版'
                      : '${ProStore.shared.plan!.label}${ProStore.shared.devUnlocked ? '・開發版' : ''}',
                  () => const ProSettingsPage(),
                ),
                _row(
                  context,
                  p,
                  SFIcons.person2Fill,
                  '好友與群組',
                  '好友積分榜、群組與共同清單',
                  () => const FriendsPage(),
                ),
                if (account != null)
                  _row(
                    context,
                    p,
                    SFIcons.handRaisedFill,
                    '排行榜與封鎖',
                    '不顯示在排行榜、已封鎖的玩家',
                    () => const BattleSettingsPage(),
                  ),
              ],
            ),
            Sec(
              header: '學習',
              children: [
                _row(
                  context,
                  p,
                  SFIcons.smallcircleFilledCircle,
                  '每日計畫',
                  plan == null
                      ? '每天 ${s.dailyGoal} 個・${levelLabel(s.level)}'
                      : '${plan.name}倒數・今天 ${plan.perDay} 個新字',
                  _goalPage,
                ),
                _row(
                  context,
                  p,
                  SFIcons.bellFill,
                  '通知',
                  !s.reminderOn
                      ? '每日提醒已關閉'
                      : (Reminders.denied.value
                            ? '通知未開啟'
                            : '每天 ${s.reminderText}'),
                  _reminderPage,
                ),
              ],
            ),
            Sec(
              header: '單字',
              children: [
                _row(
                  context,
                  p,
                  SFIcons.speakerWave2Fill,
                  '發音與震動',
                  '自動唸${s.autoSpeak ? '開' : '關'}・震動${s.haptics ? '開' : '關'}',
                  _soundPage,
                ),
                _row(
                  context,
                  p,
                  SFIcons.bookClosedFill,
                  '顯示內容',
                  _displaySummary(s),
                  _displayPage,
                ),
                _row(
                  context,
                  p,
                  SFIcons.sparkles,
                  'AI 功能',
                  CloudAI.translatorName,
                  _aiPage,
                ),
              ],
            ),
            Sec(
              header: '外觀',
              children: [
                MenuBtn(
                  label: '外觀',
                  entries: () => [
                    for (final (v, name) in appearanceOptions)
                      MenuEntry(
                        name,
                        checked: s.appearance == v,
                        onTap: () => s.update((x) => x.appearance = v),
                      ),
                  ],
                  child: RowTile(
                    title: '外觀',
                    value: appearanceOptions[s.appearance.clamp(0, 2)].$2,
                    trailing: Icon(
                      SFIcons.chevronUpDown,
                      size: 17,
                      color: p.sec,
                    ),
                  ),
                ),
                MenuBtn(
                  label: '字體',
                  entries: () => [
                    for (final (v, name) in fontOptions)
                      MenuEntry(
                        name,
                        checked: fontName == name,
                        onTap: () => s.update((x) => x.fontStyle = v),
                      ),
                  ],
                  child: RowTile(
                    title: '字體',
                    value: fontName,
                    trailing: Icon(
                      SFIcons.chevronUpDown,
                      size: 17,
                      color: p.sec,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: ThemeGrid(
                    selection: s.themeID,
                    onSelect: (id) => s.update((x) => x.themeID = id),
                  ),
                ),
              ],
            ),
            Sec(
              header: '備份',
              children: [
                RowTile(
                  title: '匯出備份',
                  titleColor: p.accent,
                  onTap: () => _export(context),
                ),
                RowTile(
                  title: '從備份還原',
                  titleColor: p.accent,
                  onTap: () => _restore(context),
                ),
              ],
            ),
            Sec(
              header: '說明',
              children: [
                RowTile(
                  title: '重看新手導覽',
                  titleColor: p.accent,
                  onTap: () {
                    _closeSettings(context);
                    // 等設定頁收起來再開始
                    Future.delayed(const Duration(milliseconds: 500), () {
                      final c = appNavigator.currentContext;
                      if (c != null && c.mounted) unawaited(Tour.start(c));
                    });
                  },
                ),
                RowTile(
                  title: '重看練習教學',
                  titleColor: p.accent,
                  onTap: () {
                    s.update((x) {
                      x.studyRulesSeen = false;
                      x.exploreTipsDone = false;
                    });
                    showAlert(context, '下次開始練習時將再次顯示教學。');
                  },
                ),
                RowTile(
                  title: '重做初始設定',
                  titleColor: p.accent,
                  onTap: () => confirmAction(
                    context,
                    '重做初始設定？',
                    message: '將重新進行程度測驗、每日新字與外觀設定。單字與學習紀錄將保留。',
                    label: '開始',
                    destructive: false,
                    onConfirm: () {
                      _closeSettings(context);
                      s.update(
                        (x) => x
                          ..welcomed = true
                          ..onboarded = false,
                      );
                    },
                  ),
                ),
                RowTile(title: '字典', value: '${Dict.all.length} 個內建單字'),
                RowTile(title: '版本', value: '$appVersion($appBuild)'),
                RowTile(
                  title: '關於與授權',
                  chevron: true,
                  onTap: () => pushPage(context, const AboutPage()),
                ),
              ],
            ),
            Sec(
              header: '重設與清除',
              children: [
                RowTile(
                  title: '重設所有學習進度',
                  titleColor: p.destructive,
                  onTap: () => confirmAction(
                    context,
                    '重設所有學習進度？',
                    message: '單字將保留，進度與紀錄歸零。其他裝置同步後亦同，且無法復原。',
                    label: '重設',
                    onConfirm: _store.resetProgress,
                  ),
                ),
                RowTile(
                  title: '清除所有單字與紀錄',
                  titleColor: p.destructive,
                  onTap: () => confirmAction(
                    context,
                    '清除所有單字與紀錄？',
                    message: '單字、清單與紀錄將全部刪除，包含雲端及其他裝置，且無法復原。',
                    label: '全部清除',
                    onConfirm: _store.wipe,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// 雲端 AI：開關、用量（今天和本週用了幾成、什麼時候重置）和資料說明放在同一塊
class CloudAISection extends StatefulWidget {
  const CloudAISection({super.key});
  @override
  State<CloudAISection> createState() => _CloudAISectionState();
}

class _CloudAISectionState extends State<CloudAISection> {
  AIQuota? _quota;
  bool _read = false;

  @override
  void initState() {
    super.initState();
    if (!CloudAI.eligible) return;
    unawaited(
      AIQuota.load().then((q) {
        if (!mounted) return;
        setState(() {
          _quota = q;
          _read = true;
        });
      }),
    );
  }

  /// 只顯示百分比和重置時間，不寫次數（使用者決定）。還沒讀到時先留一樣高的空位，讀到後畫面不會跳
  Widget _row(Palette p, String title, AIQuotaWindow? w) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(title, style: ts(F.body, c: p.ink)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  w?.resetText() ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ts(F.foot, c: p.sec),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                w == null ? '—' : '已使用 ${w.percent}%',
                style: ts(F.sub, c: p.sec),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ThinBar(value: (w?.percent ?? 0) / 100),
        ],
      ),
    ),
  );

  /// 打開前先說明資料會送去哪裡
  void _turn(bool on) {
    final s = AppSettings.shared;
    if (!on) return s.update((x) => x.cloudAI = false);
    showAlert(
      context,
      '使用雲端 AI？',
      message: CloudAI.disclosure,
      actions: [
        const AlertAction('不同意'),
        AlertAction(
          '同意',
          bold: true,
          onTap: () => s.update((x) => x.cloudAI = true),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context), q = _quota;
    final usable = CloudAI.eligible, on = CloudAI.available;
    return Sec(
      header: '雲端 AI',
      footer: Cloud.shared.signedIn ? null : '登入後即可使用雲端 AI。',
      children: [
        Opacity(
          opacity: usable ? 1 : .4,
          child: SwitchRow(
            title: 'Anthropic Claude',
            value: on,
            onChanged: usable ? _turn : (_) {},
          ),
        ),
        if (on && _read && q == null)
          const NoteRow('目前無法讀取用量，請稍後再試。')
        else if (on) ...[
          _row(p, '今日', q?.day),
          _row(p, '本週', q?.week),
        ],
        RowTile(
          title: '資料使用說明',
          chevron: true,
          onTap: () => pushPage(
            context,
            NavPage(
              title: '資料使用說明',
              large: true,
              slivers: [
                Sec(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(CloudAI.disclosure, style: ts(F.body)),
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
}
