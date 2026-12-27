// 主頁：今天的進度、開始學習、清單、考古題和字庫。排版照 iOS 版 StudyTab。

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' show kDebugMode;

import 'package:material_ui/material_ui.dart';

import 'battle.dart';
import 'ink.dart';
import 'dictionary.dart';
import 'exam.dart';
import 'friends.dart' show FriendsPage;
import 'models.dart';
import 'sense_views.dart';
import 'senses.dart';
import 'settings.dart';
import 'sheets.dart';
import 'store.dart';
import 'study_flow.dart';
import 'theme.dart';
import 'tour.dart';
import 'widgets.dart';
import 'whats_new.dart';
import 'word_quota.dart';
import 'sf_icons.dart';

class HomeTab extends StatelessWidget {
  const HomeTab({super.key, required this.onFindWords});
  final VoidCallback onFindWords;

  AppStore get _store => AppStore.shared;
  AppSettings get _settings => AppSettings.shared;

  /// 最近兩週裡，最後一次答「不會」的字
  List<Word> _recentlyMissed() {
    final since = DateTime.now().subtract(const Duration(days: 14));
    final latest = <String, int>{};
    for (final l in _store.logs.reversed) {
      if (l.date.isBefore(since)) break;
      latest.putIfAbsent(l.term, () => l.result);
    }
    final missed = {
      for (final e in latest.entries)
        if (e.value == Grade.again.index) e.key,
    };
    return missed.isEmpty
        ? const []
        : _store.words.where((w) => missed.contains(w.term)).toList();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([appData, SenseStore.shared]),
      builder: (context, _) {
        final p = Palette.of(context);
        final stats = _store.stats;
        final plan = ExamPlan.of(_settings, _store.words, stats.newToday);
        // 結算畫面讀設定裡的今日目標（只存值，不通知）
        _settings.examGoal = plan?.perDay;
        final newLeft = max(
          0,
          (plan?.perDay ?? _settings.dailyGoal) - stats.newToday,
        );
        final studyable = _store.studyable.toList();
        final due = studyable.where((w) => w.isDue).toList();
        final fresh = studyable.where((w) => w.isNew).toList()
          ..sort((a, b) => a.addedAt.compareTo(b.addedAt));
        final newWords = fresh.take(newLeft).toList();
        final today = [...due, ...newWords];
        // 倒數開著時，新字不夠就從目標級數補進「我的單字」，所以只要還有目標字就能開始
        final canTopUp =
            plan != null && plan.remaining > 0 && newWords.length < newLeft;
        List<Word> todayWords() {
          if (!canTopUp) return today;
          final have = _store.words.map((w) => w.term.toLowerCase()).toSet();
          final more = [
            for (final e in plan.pool(have).take(newLeft - newWords.length))
              ?_store.add(e),
          ];
          return [...today, ...more];
        }

        final missed = _recentlyMissed();

        return LargePage(
          title: '主頁',
          actions: [
            BarIcon(
              icon: SFIcons.person2Fill,
              label: '好友與群組',
              color: Palette.of(context).accent,
              onTap: () => pushPage(context, const FriendsPage()),
            ),
          ],
          slivers: [
            if (QuotaBanner.showing)
              const SliverPadding(
                padding: EdgeInsets.fromLTRB(pageX, 8, pageX, 8),
                sliver: SliverToBoxAdapter(child: QuotaBanner()),
              ),
            Sec(
              tour: 'today',
              // debug 版長按日期：重看「本次更新內容」導覽（驗證用）
              headerWidget: GestureDetector(
                onLongPress: kDebugMode
                    ? () => unawaited(WhatsNew.preview(context))
                    : null,
                child: Text(
                  monthDayWeekFull(DateTime.now()),
                  style: ts(F.sub, w: w6, c: Palette.of(context).sec),
                ),
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
                  child: Column(
                    children: [
                      if (plan != null) ...[
                        _countdown(p, plan),
                        const SizedBox(height: 12),
                        Container(height: .5, color: p.separator),
                        const SizedBox(height: 12),
                      ],
                      _todayRing(context, p, stats, due.length, plan),
                      const SizedBox(height: 12),
                      _startButton(
                        context,
                        p,
                        today,
                        studyable,
                        newLeft,
                        canTopUp ? todayWords : null,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            // 單字對戰有自己的一張卡片，才不會像清單裡多一列
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(pageX, 0, pageX, sectionGap),
              sliver: SliverToBoxAdapter(child: _battleCard(context, p)),
            ),
            Sec(
              header: '練習',
              children: [
                _actionRow(
                  p,
                  '自由練習',
                  '隨機測驗尚未掌握的單字',
                  Icon(SFIcons.infinity, size: 22, color: p.accent),
                  studyable.isEmpty
                      ? null
                      : () => startStudy(
                          context,
                          '自由練習',
                          studyable.where((w) => !w.isMastered).toList()
                            ..shuffle(),
                        ),
                ),
                // 有對照字才出現（資料在背景同步，主頁的 listenable 已含 SenseStore，同步完會重畫）
                if (SenseStore.shared.contrastTerms.isNotEmpty)
                  _actionRow(
                    p,
                    '對照字練習',
                    '練習同形異義字',
                    Icon(SFIcons.checklist, size: 20, color: p.accent),
                    () =>
                        presentSheet(context, (_) => const ContrastQuizPage()),
                  ),
                _actionRow(
                  p,
                  '學習紀錄',
                  '查看每日練習的單字',
                  Icon(SFIcons.calendar, size: 20, color: p.accent),
                  () => showHistory(context, _store.logs.reversed.toList()),
                ),
              ],
            ),
            Sec(
              header: '我的清單',
              children: [
                _listRow(
                  context,
                  p,
                  '我的單字',
                  SFIcons.bookClosedFill,
                  _store.words.where((w) => w.inMyWords).toList(),
                ),
                _listRow(
                  context,
                  p,
                  '喜歡',
                  SFIcons.heartFill,
                  _store.words.where((w) => w.favorite).toList(),
                ),
                for (final l in _store.lists)
                  _listRow(
                    context,
                    p,
                    l.name,
                    SFIcons.listBulletRectangle,
                    _store.wordsIn(l),
                  ),
                if (missed.isNotEmpty)
                  _listRow(
                    context,
                    p,
                    '最近答錯',
                    SFIcons.exclamationmarkCircleFill,
                    missed,
                  ),
              ],
            ),
            SliverToBoxAdapter(child: _quotaUsage(p)),
            if (ExamStore.all.isNotEmpty)
              ValueListenableBuilder(
                valueListenable: ExamStore.kind,
                builder: (context, kind, _) => Sec(
                  tour: 'exams',
                  header: '考古題',
                  footer: '題目取自${kind.org}公布試題。',
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Segmented<ExamKind>(
                        items: [for (final k in ExamKind.values) (k, k.label)],
                        value: kind,
                        onChanged: ExamStore.choose,
                      ),
                    ),
                    for (final e in ExamStore.all.where((e) => e.kind == kind))
                      _actionRow(
                        p,
                        e.title,
                        '${e.questionCount} 題・${e.sections.map((s) => s.endsWith('字') ? s : s.substring(0, 2)).join(' ')}',
                        Text(
                          '${e.year}',
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.visible,
                          style: ts(F.sub, w: w7, c: p.hsnuNavy),
                        ),
                        () => presentFull(context, ExamView(exam: e)),
                      ),
                  ],
                ),
              ),
            Sec(
              header: '大考詞彙',
              children: [
                for (final d in Deck.examDecks) _deckRow(context, p, d),
              ],
            ),
            Sec(
              header: '國中小・檢定考試',
              footer: '尚未學習的單字將加入「我的單字」。',
              children: [
                for (final d in Deck.testDecks) _deckRow(context, p, d),
              ],
            ),
          ],
        );
      },
    );
  }

  /// 我的清單的配額文字（iOS 的 QuotaUsage）：超過上限時紅字
  Widget _quotaUsage(Palette p) {
    final used = WordQuota.used();
    final text = WordQuota.usage(used, unlimited: WordQuota.unlimited);
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
      child: Text(
        text,
        style: ts(
          F.foot,
          w: w6,
          c: used >= WordQuota.limit ? p.destructive : p.sec,
        ),
      ),
    );
  }

  /// 距學測 N 天，和倒數要今天做的事
  Widget _countdown(Palette p, ExamPlan e) {
    final sub = e.daysLeft == 0
        ? '請放鬆心情，您已準備充分。'
        : e.reviewOnly
        ? '最後兩週僅複習，不再新增單字'
        : e.remaining == 0
        ? '第 1–${e.top} 級均已學習，請專注複習'
        : '每天${e.capped ? '上限' : ''} ${e.perDay} 個新字・還剩 ${e.remaining} 字';
    return MergeSemantics(
      child: Row(
        children: [
          SizedBox(
            width: 64,
            child: Column(
              children: [
                Text(
                  '${e.daysLeft}',
                  style: ts(34, w: w7, c: p.accent, h: 1.1),
                ),
                Text(
                  '天',
                  style: ts(F.cap, w: w7, c: p.sec),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.daysLeft == 0
                      ? '今天就是${e.name}'
                      : '距${e.name}還有 ${e.daysLeft} 天',
                  style: ts(F.headline, w: w6),
                ),
                const SizedBox(height: 3),
                Text(sub, style: ts(F.cap, c: p.sec)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _todayRing(
    BuildContext context,
    Palette p,
    Stats stats,
    int dueCount,
    ExamPlan? plan,
  ) {
    final goal = plan?.perDay ?? _settings.dailyGoal;
    final progress = goal == 0 ? 1.0 : min(1.0, stats.newToday / goal);
    return Row(
      children: [
        Semantics(
          label: '今天新字 ${stats.newToday} 個，目標 $goal 個',
          child: ExcludeSemantics(
            child: SizedBox(
              width: 112,
              height: 112,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: progress),
                duration: const Duration(milliseconds: 700),
                curve: Curves.easeOutCubic,
                builder: (_, v, child) => CustomPaint(
                  painter: Ring(
                    track: p.accent.withValues(alpha: .22),
                    parts: [(v, p.accent)],
                    width: 12,
                    round: true,
                    // iOS 的 stroke 畫在框線正中間，外圈比 112 再大半個線寬
                    outset: 6,
                  ),
                  child: child,
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${stats.newToday}', style: ts(34, w: w7, h: 1.1)),
                      Text(
                        '/ $goal 新字',
                        style: ts(F.cap, w: w6, c: p.sec),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 22),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (stats.newToday == 0) ...[
                Text(
                  '今日尚未開始',
                  style: ts(F.sub, w: w6, c: p.accent),
                ),
                const SizedBox(height: 12),
              ],
              _statLine(
                p,
                Icon(SFIcons.arrow2Circlepath, size: 18, color: p.accent),
                '待複習',
                '$dueCount 個',
              ),
              const SizedBox(height: 12),
              // 倒數開著時目標由考試日期決定，不能在這裡改
              if (plan != null)
                _statLine(
                  p,
                  Icon(SFIcons.target, size: 18, color: p.accent),
                  '每日目標',
                  '$goal 個',
                )
              else
                MenuBtn(
                  label: '每日目標',
                  entries: () => [
                    const MenuEntry('每日新字', header: true),
                    for (final n in const [5, 10, 15, 20, 30, 50])
                      MenuEntry(
                        '$n 個',
                        checked: n == goal,
                        onTap: () => _settings.update((s) => s.dailyGoal = n),
                      ),
                  ],
                  child: _statLine(
                    p,
                    Icon(SFIcons.target, size: 18, color: p.accent),
                    '每日目標',
                    '$goal 個 ▾',
                  ),
                ),
              const SizedBox(height: 12),
              _statLine(
                p,
                // 鳳凰紅主題的連續火焰用暖黃（iOS 的 phoenixPop），其他主題維持主色
                Flame(
                  size: 18,
                  color: AppSettings.shared.theme.id == 'phoenix'
                      ? const Color(0xFFDB940D)
                      : p.accent,
                ),
                '連續',
                '${stats.streak} 天',
              ),
            ],
          ),
        ),
      ],
    );
  }

  // 放不下（小螢幕、字放大）就整行縮小，數字不能被切掉
  Widget _statLine(Palette p, Widget icon, String label, String value) =>
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: 20, child: Center(child: icon)),
            const SizedBox(width: 8),
            Text(label, style: ts(F.sub, c: p.sec)),
            const SizedBox(width: 8),
            Text(
              value,
              style: ts(F.sub, w: w6, c: p.ink),
            ),
          ],
        ),
      );

  Widget _startButton(
    BuildContext context,
    Palette p,
    List<Word> today,
    List<Word> studyable,
    int newLeft,
    List<Word> Function()? topUp,
  ) {
    final empty = today.isEmpty && topUp == null;
    String? hint;
    if (studyable.isEmpty && empty) {
      hint = '請先至「新增」或「探索」加入單字。';
    } else if (empty) {
      final end = addDays(startOfDay(DateTime.now()), 2);
      final n = studyable
          .where((w) => !w.isNew && (w.dueDate ?? DateTime(1970)).isBefore(end))
          .length;
      if (n > 0) hint = '明天有 $n 個單字待複習';
    }
    return Column(
      children: [
        PrimaryButton(
          label: empty ? (newLeft > 0 ? '前往探索新單字' : '今日任務已完成') : '開始今日學習',
          icon: empty
              ? (newLeft > 0 ? SFIcons.sparkles : SFIcons.checkmark)
              : SFIcons.playFill,
          onTap: empty
              ? (newLeft > 0 ? onFindWords : null)
              : () => startStudy(context, '今日學習', topUp?.call() ?? today),
        ),
        if (hint != null) ...[
          const SizedBox(height: 8),
          Text(hint, style: ts(F.cap, c: p.sec)),
        ],
      ],
    );
  }

  /// 進入單字對戰：主題色的卡片，一眼看出一場對戰是什麼樣子
  /// 「單字遊戲」：單字對戰的主色卡片，附一顆圓鈕
  Widget _battleCard(BuildContext context, Palette p) {
    final fg = p.onAccent;
    Widget chip(String t) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      // 標籤淡底要疊在主題色卡片上，不然深色模式下會變成深底深字
      decoration: BoxDecoration(
        color: Color.alphaBlend(fg.withValues(alpha: .18), p.accent),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        t,
        style: ts(F.cap, w: w6, c: fg),
      ),
    );
    Widget gameRow(
      String title,
      String sub,
      List<String> tags,
      String illus,
      VoidCallback onTap,
    ) => Tap(
      label: '$title，$sub',
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: ts(F.title2, w: w7, c: fg),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    sub,
                    maxLines: 2,
                    style: ts(F.sub, c: fg.withValues(alpha: .85)),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [for (final t in tags) chip(t)],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            // iOS：白色圓鈕＋墨線＋硬陰影，中間放單色插畫（用主題色）
            Container(
              width: 54,
              height: 54,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: fg,
                border: Border.all(color: p.inkOutline, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: p.inkShadow,
                    offset: inkShift,
                    blurRadius: 0,
                  ),
                ],
              ),
              child: Illus(illus, size: 30, color: p.accent),
            ),
          ],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Text(
            '單字遊戲',
            style: ts(F.sub, w: w6, c: p.sec),
          ),
        ),
        TourSpot(
          'battle',
          child: InkBox(
            fill: p.accent,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: gameRow(
              '單字對戰',
              '即時配對，比較準確度與速度',
              const ['10 回合', '每題 10 秒', '積分配對'],
              'IllusBattle',
              () => presentFull(context, const BattlePage()),
            ),
          ),
        ),
      ],
    );
  }

  Widget _actionRow(
    Palette p,
    String title,
    String sub,
    Widget icon,
    VoidCallback? onTap,
  ) => Opacity(
    opacity: onTap == null ? .4 : 1,
    child: RowTile(
      leading: icon,
      leadingWidth: 28,
      title: title,
      subtitle: sub,
      chevron: true,
      onTap: onTap,
    ),
  );

  Widget _listRow(
    BuildContext context,
    Palette p,
    String name,
    IconData icon,
    List<Word> words,
  ) {
    final due = words.where((w) => w.isDue).length;
    return Opacity(
      opacity: words.isEmpty ? .55 : 1,
      child: RowTile(
        leading: Icon(icon, size: 22, color: p.accent),
        leadingWidth: 28,
        title: name,
        subtitle: due > 0 ? '$due 個待複習' : null,
        value: '${words.length} 個',
        trailing: Icon(
          SFIcons.playCircleFill,
          size: 20,
          color: words.isEmpty ? p.sec.withValues(alpha: .4) : p.accent,
        ),
        onTap: words.isEmpty
            ? null
            : () => startStudy(context, name, List.of(words)..shuffle()),
      ),
    );
  }

  Widget _deckRow(BuildContext context, Palette p, Deck d) {
    final entries = Dict.entriesOfDeck(d);
    return RowTile(
      leading: Text(
        d.label.substring(0, 1),
        style: ts(F.headline, w: w6, c: p.accent),
      ),
      leadingWidth: 28,
      title: d.label,
      subtitle: '${grouped(entries.length)} 個單字・${d.subtitle}',
      chevron: true,
      onTap: () {
        final have = _store.words.map((w) => w.term.toLowerCase()).toSet();
        final picked =
            entries.where((e) => !have.contains(e.w.toLowerCase())).toList()
              ..shuffle();
        final words = [
          for (final e in picked.take(_settings.dailyGoal)) ?_store.add(e),
        ];
        if (words.isEmpty) return;
        startStudy(context, d.label, words);
      },
    );
  }
}
