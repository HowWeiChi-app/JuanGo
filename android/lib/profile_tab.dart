// 我的：連續天數、統計、日曆、成就，以及設定。排版照 iOS 版 ProfileTab。

import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'ink.dart';
import 'about_page.dart';
import 'account_page.dart';
import 'battle.dart';
import 'cloud.dart';
import 'dictionary.dart';
import 'models.dart';
import 'onboarding.dart';
import 'pro.dart';
import 'services.dart';
import 'settings.dart';
import 'sheets.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';
import 'words_tab.dart';
import 'word_report.dart';
import 'squircle.dart';
import 'cloud_ai.dart';
import 'sf_icons.dart';

AppStore get _store => AppStore.shared;
AppSettings get _settings => AppSettings.shared;

/// 字體選項，編號和 iOS（main110 的 FontOrder）相同：1 手札、4 圓體
const fontOptions = [(0, '系統'), (1, '手札'), (2, '襯線'), (3, '等寬'), (4, '圓體')];
const appearanceOptions = [(0, '跟隨系統'), (1, '淺色'), (2, '深色')];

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
      padding: const EdgeInsets.all(16),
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
                if (n > 0) Icon(SFIcons.chevronRight, size: 20, color: p.ter),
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

  Widget _badges(Palette p, Stats s) {
    final earned = BadgeKind.all.fold<int>(
      0,
      (n, k) => n + k.earned(k.value(s)),
    );
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('成就', style: ts(F.headline, w: w7)),
              ),
              Text(
                '已解鎖 $earned 枚',
                style: ts(F.cap, w: w6, c: p.sec),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final k in BadgeKind.all)
                Expanded(
                  child: BadgeMedal(kind: k, value: k.value(s), size: 56),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ListenableBuilder(
      listenable: appData,
      builder: (context, _) {
        final s = _store.stats;
        return LargePage(
          title: '我的',
          actions: [
            BarIcon(
              icon: SFIcons.sliderHorizontal3,
              label: '設定',
              color: p.accent,
              onTap: () => presentSheet(context, (_) => const SettingsPage()),
            ),
          ],
          slivers: [
            Sec(children: [_streakCard(p, s)]),
            Sec(
              header: '統計',
              children: [
                _statRow(p, '今天練習', s.studiedToday, Icon(SFIcons.checklist, size: 22, color: p.accent)),
                _statRow(p, '學過的字', s.learnedTotal, Icon(SFIcons.book, size: 22, color: p.accent)),
                _statRow(p, '精通', s.masteredTotal, SymbolIcon('crown', size: 22, color: p.accent)),
                _statRow(p, '待複習', s.dueCount, Icon(SFIcons.arrow2Circlepath, size: 22, color: p.accent)),
              ],
            ),
            Sec(children: [_calendar(context, p, s)]),
            Sec(children: [_badges(p, s)]),
            Sec(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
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
  const SettingsPage({super.key});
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
    listenable: Listenable.merge([appData, Reminders.denied]),
    builder: (context, _) =>
        NavPage(title: title, slivers: slivers(Palette.of(context))),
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
        ? '考前兩週只複習，不加新字。'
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
        footer: '自動計算每天的新字量，不夠時從大考詞彙補進「我的單字」。',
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
            title: '練習和探索時自動唸',
            value: s.autoSpeak,
            onChanged: (v) => s.update((x) => x.muted = !v),
          ),
          SwitchRow(
            title: '打開單字詳情時自動唸',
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
                Icon(SFIcons.tortoise, size: 18, color: p.sec),
                const SizedBox(width: 8),
                Expanded(
                  child: Slider(
                    value: s.speechRate.clamp(.3, .6),
                    min: .3,
                    max: .6,
                    onChanged: (v) => s.update((x) => x.speechRate = v),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(SFIcons.hare, size: 18, color: p.sec),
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

  // 照 iOS 的 AI 翻譯設定：開關、目前使用、雲端 AI（Pro）的說明文字。Android 沒有自訂 API 和裝置端模型
  Widget _aiPage() => _SubPage('AI 翻譯', (p) {
    final s = _settings;
    final cloudUsable = Cloud.shared.signedIn && ProStore.shared.isPro;
    return [
      Sec(
        footer: s.aiTranslate ? '字典未收錄的單字以 AI 翻譯。' : '關閉後，字典沒有的字要自己填寫意思。',
        children: [
          SwitchRow(
            title: 'AI 翻譯',
            value: s.aiTranslate,
            onChanged: (v) => s.update((x) => x.aiTranslate = v),
          ),
          if (s.aiTranslate)
            RowTile(title: '目前使用', value: CloudAI.translatorName),
        ],
      ),
      if (ProStore.shared.isPro)
        Sec(
          footer: Cloud.shared.signedIn ? CloudAI.disclosure : '登入後即可使用雲端 AI。',
          children: [
            Opacity(
              opacity: cloudUsable ? 1 : .4,
              child: SwitchRow(
                title: '雲端 AI（Anthropic Claude）',
                value: cloudUsable && s.cloudAI,
                onChanged: cloudUsable
                    ? (v) => s.update((x) => x.cloudAI = v)
                    : (_) {},
              ),
            ),
          ],
        ),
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
    showAlert(c, '打不開系統設定', message: '請到系統的「設定 › 應用程式 › 捲字 › 通知」打開。');
  }

  Widget _reminderPage() => _SubPage('每日提醒', (p) {
    final s = _settings;
    final blocked = s.reminderOn && Reminders.denied.value;
    return [
      Sec(
        footer: blocked ? '通知未開啟，收不到提醒。' : null,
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
                value: s.reminderText,
                chevron: true,
                onTap: () => _pickReminder(c),
              ),
            ),
          if (blocked)
            Builder(
              builder: (c) => RowTile(
                title: '開啟系統設定',
                titleColor: p.accent,
                onTap: () => _openNotificationSettings(c),
              ),
            ),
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
      if (c.mounted) showAlert(c, '這個檔案讀不出來');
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
            Sec(
              header: '帳號',
              children: [
                _row(
                  context,
                  p,
                  SFIcons.personCircleFill,
                  '帳號',
                  account == null ? '登入後可雲端備份和單字對戰' : '已登入 ${account.email}',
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
                  '每日提醒',
                  !s.reminderOn
                      ? '關閉'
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
                  'AI 翻譯',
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
              footer: '匯出檔不含 API key。',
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
                  onTap: () => confirmAction(
                    context,
                    '重看新手導覽？',
                    message: '單字和學習紀錄會保留。',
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
                RowTile(
                  title: '重看學習教學',
                  titleColor: p.accent,
                  onTap: () {
                    s.update((x) {
                      x.studyRulesSeen = false;
                      x.exploreTipsDone = false;
                    });
                    showAlert(context, '下次開始練習、回到探索時會再顯示教學。');
                  },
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
                    message: '單字、清單和紀錄會全部刪除，包含雲端和其他裝置，無法復原。',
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
