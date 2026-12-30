import 'dart:async';

// 探索：一次一張字卡，左右滑換字，點兩下收藏。排版照 iOS 版 ExploreTab。

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

import 'ink.dart';
import 'cloud_ai.dart';
import 'demo.dart';
import 'dictionary.dart';
import 'exam.dart';
import 'models.dart';
import 'services.dart';
import 'settings.dart';
import 'sheets.dart';
import 'store.dart';
import 'theme.dart';
import 'tour.dart';
import 'widgets.dart';
import 'sf_icons.dart';
import 'words_tab.dart' show PosChip;

class ExploreTab extends StatefulWidget {
  const ExploreTab({super.key});
  @override
  State<ExploreTab> createState() => _ExploreTabState();
}

class _ExploreTabState extends State<ExploreTab> {
  AppStore get _store => AppStore.shared;
  AppSettings get _settings => AppSettings.shared;

  Deck _deck = Deck.recommended;
  final _levels = <String>{};
  String? _pos;
  List<DictEntry> _feed = const [];
  int _index = 0;
  final _ribbon = ScrollController();
  // 索引帶每顆字一個 key，好讓選中的字捲到中間（照 iOS scrollTo(anchor: .center)）
  List<GlobalKey> _chipKeys = const [];

  /// 字卡一頁一張：跟著手指走，放開就滑到定位。換字庫或篩選時整個換新，從第一張開始
  PageController _pages = PageController();
  Timer? _speakLater;

  @override
  void dispose() {
    _speakLater?.cancel();
    _pages.dispose();
    _ribbon.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _rebuild();
  }

  void _rebuild() {
    var pool = Dict.entriesOfDeck(_deck);
    if (_levels.isNotEmpty) {
      pool = pool.where((e) => _levels.contains(e.lv)).toList();
    }
    if (_pos != null) {
      pool = pool.where((e) => e.posTags.contains(_pos)).toList();
    }
    List<DictEntry> mixed(Iterable<DictEntry> e) => e.toList()..shuffle();
    if (_deck == Deck.recommended && _levels.isEmpty) {
      final found = examLevels.indexOf(_settings.level);
      final i = found < 0 ? 2 : found;
      final near = examLevels
          .sublist((i - 1).clamp(0, 5), (i + 2).clamp(0, 6))
          .toSet();
      final saved = _store.words.map((w) => w.term).toSet();
      _feed = [
        ...mixed(
          pool.where((e) => near.contains(e.lv) && !saved.contains(e.w)),
        ),
        ...mixed(pool.where((e) => !near.contains(e.lv))),
      ];
    } else {
      // 還沒收藏的排前面：探索就是為了找新字
      bool mine(DictEntry e) => _store.word(e.w)?.inMyWords ?? false;
      _feed = [
        ...mixed(pool.where((e) => !mine(e))),
        ...mixed(pool.where(mine)),
      ];
    }
    if (demoOn) {
      final i = _feed.indexWhere((e) => e.w == demoFirstWord);
      if (i > 0) _feed.insert(0, _feed.removeAt(i));
    }
    _index = 0;
    final old = _pages;
    _pages = PageController();
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    _chipKeys = [for (var i = 0; i < _feed.length; i++) GlobalKey()];
    if (_ribbon.hasClients) _ribbon.jumpTo(0);
    if (_feed.isNotEmpty) _speak(_feed.first);
  }

  void _speak(DictEntry e) {
    if (_settings.autoSpeak) Speech.say(e.w);
  }

  void _update(VoidCallback change) {
    setState(() {
      change();
      _rebuild();
    });
  }

  void _toggle(DictEntry e) {
    final w = _store.word(e.w);
    if (w != null && w.inMyWords) {
      _store.removeFromMyWords(w);
    } else {
      if (_store.add(e) == null) return;
      Feedback2.success();
    }
  }

  List<MenuEntry> _deckEntries() => [
    for (final d in Deck.values)
      MenuEntry(
        d.label,
        subtitle: '${grouped(Dict.entriesOfDeck(d).length)} 個單字・${d.subtitle}',
        checked: d == _deck,
        onTap: () => _update(() => _deck = d),
      ),
  ];

  /// 篩選選單的項目：等級與詞性放在同一個選單，用分段標題分開，點了不關（照 iOS）
  List<MenuEntry> _filterEntries() {
    const pos = [('n.', '名詞'), ('v.', '動詞'), ('adj.', '形容詞'), ('adv.', '副詞')];
    return [
      const MenuEntry('等級', header: true),
      for (final lv in examLevels)
        MenuEntry(
          levelLabel(lv),
          checked: _levels.contains(lv),
          keepOpen: true,
          onTap: () => _update(
            () => _levels.contains(lv) ? _levels.remove(lv) : _levels.add(lv),
          ),
        ),
      const MenuEntry('詞性', header: true),
      for (final (v, name) in pos)
        MenuEntry(
          name,
          checked: _pos == v,
          keepOpen: true,
          onTap: () => _update(() => _pos = _pos == v ? null : v),
        ),
      if (_levels.isNotEmpty || _pos != null)
        MenuEntry(
          '清除篩選',
          onTap: () => _update(() {
            _levels.clear();
            _pos = null;
          }),
        ),
    ];
  }

  void _go(int next) {
    if (next < 0 || next >= _feed.length) return;
    final near = (next - _index).abs() == 1;
    _select(next);
    if (near && !MediaQuery.disableAnimationsOf(context)) {
      _pages.animateToPage(
        next,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else {
      _pages.jumpToPage(next);
    }
  }

  void _select(int next) {
    if (next == _index) return;
    setState(() => _index = next);
    _centerRibbon(next);
    // 滑過一半就換選中的字，但停下來才唸：滑到一半又滑回來不會唸錯字
    _speakLater?.cancel();
    _speakLater = Timer(const Duration(milliseconds: 250), () {
      if (mounted) _speak(_feed[_index]);
    });
  }

  /// 索引帶把選中的字捲到中間（照 iOS）。還沒建出來的字先大致捲到附近（字寬不一，只是近似），再精準置中。
  void _centerRibbon(int next) {
    if (!_ribbon.hasClients) return;
    if (_chipKeys[next].currentContext == null) {
      final max = _ribbon.position.maxScrollExtent;
      _ribbon.jumpTo((next * 80.0 - 120).clamp(0.0, max));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _chipKeys[next].currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.5,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  /// 左右留白：一般手機 20；寬螢幕（iPad、摺疊機展開）把單字欄置中，最寬 640（照 iOS deckMargin）
  double _deckMargin(double width) {
    final m = (width - 640) / 2;
    return m > 20 ? m : 20;
  }

  /// 單字標本：一頁一張，左右滑跟著手指走，下一張從旁邊接著進來；按箭頭也是滑過去（照 iOS）
  Widget _specimen(Palette p, double margin) => Stack(
    children: [
      // 導覽亮起的位置：放在外面，不然滑動時會有兩張卡搶同一個
      Positioned.fill(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: margin),
          child: const TourSpot('explore', child: SizedBox.expand()),
        ),
      ),
      PageView.builder(
        key: ObjectKey(_pages),
        controller: _pages,
        // 卡片的陰影不要被切掉
        clipBehavior: Clip.none,
        itemCount: _feed.length,
        onPageChanged: _select,
        itemBuilder: (_, i) => _page(i, margin),
      ),
    ],
  );

  Widget _page(int i, double margin) {
    final e = _feed[i];
    return Padding(
      key: ValueKey(e.w),
      padding: EdgeInsets.symmetric(horizontal: margin),
      child: ExploreCard(
        entry: e,
        isSaved: _store.word(e.w)?.inMyWords ?? false,
        canPrev: i > 0,
        canNext: i + 1 < _feed.length,
        onPrev: () => _go(i - 1),
        onNext: () => _go(i + 1),
        onToggle: () => _toggle(e),
        onList: () => showAddToList(context, (list) {
          final was = _store.word(e.w)?.inMyWords ?? false;
          _store.add(e, list: list, myWords: list == null || was);
          // 收進我的單字才震動（照 iOS sensoryFeedback 的 isSaved 變化）
          if (!was && (_store.word(e.w)?.inMyWords ?? false)) {
            Feedback2.success();
          }
        }),
        onLookup: (t) => showWordConfirm(context, t),
      ),
    );
  }

  /// 底部單字索引帶：可直接點選跳字，已收藏的字有書籤（照 iOS：膠囊 38 高，選中的字半粗、有書籤用 caption2）
  Widget _ribbonBar(Palette p, double margin) => SizedBox(
    height: 44,
    child: ListView.separated(
      controller: _ribbon,
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.symmetric(horizontal: margin),
      itemCount: _feed.length,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (_, j) {
        final e = _feed[j];
        final selected = j == _index;
        final saved = _store.word(e.w)?.inMyWords ?? false;
        final fg = selected ? p.onAccent : p.ink;
        // 水平列表會把項目的高度撐成整列高（44），所以用 Center 讓膠囊維持 38
        return Center(
          key: _chipKeys[j],
          child: PillButton(
            semantic: e.w,
            height: 38,
            fill: selected ? p.accent : p.card,
            onTap: () => _go(j),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  e.w,
                  style: ts(F.sub, w: selected ? w6 : null, c: fg),
                ),
                if (saved) ...[
                  const SizedBox(width: 4),
                  Icon(
                    SFIcons.bookmarkFill,
                    size: F.cap2,
                    color: selected ? p.onAccent : p.accent,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final top = MediaQuery.paddingOf(context).top;
    final margin = _deckMargin(MediaQuery.sizeOf(context).width);
    return ListenableBuilder(
      listenable: appData,
      // 透明：紙質底紋由外層 Readable／殼層的 PaperBackground 負責，這裡不能再蓋一層實色
      builder: (context, _) => ColoredBox(
        color: Colors.transparent,
        child: Column(
          children: [
            // 頂列（照 iOS）：中間是字庫選單膠囊，右邊是聲音＋篩選的墨線膠囊
            SizedBox(
              height: top + 58,
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, top + 6, 16, 4),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // 字庫：中間的膠囊，點了從膠囊本身展開成選單
                    MenuBtn(
                      centered: true,
                      width: 280,
                      entries: _deckEntries,
                      // 和右邊的 ownbar 同一套長膠囊（OwnBar w:），按下、陰影、位移都一樣
                      button: (open) => OwnBar(
                        w: 136,
                        children: [
                          Tap(
                            dim: false,
                            label: '切換字庫',
                            onTap: open,
                            child: Center(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      _deck.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: ts(
                                        F.sub,
                                        w: w7,
                                        c: Palette.of(context).accent,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    SFIcons.chevronUpDown,
                                    size: F.cap2,
                                    color: Palette.of(context).accent,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // 右邊：聲音＋篩選，從膠囊本身展開成篩選選單
                    Align(
                      alignment: Alignment.centerRight,
                      child: MenuBtn(
                        entries: _filterEntries,
                        button: (open) {
                          final accent = Palette.of(context).accent;
                          final filtered = _levels.isNotEmpty || _pos != null;
                          return OwnBar(
                            children: [
                              Tap(
                                dim: false,
                                label: _settings.autoSpeak
                                    ? '關閉自動朗讀單字'
                                    : '開啟自動朗讀單字',
                                onTap: () {
                                  _settings.update((s) => s.muted = !s.muted);
                                },
                                child: Center(
                                  child: Icon(
                                    _settings.autoSpeak
                                        ? SFIcons.speakerWave2Fill
                                        : SFIcons.speakerSlashFill,
                                    size: F.title3,
                                    color: accent,
                                  ),
                                ),
                              ),
                              Tap(
                                dim: false,
                                label: '篩選',
                                onTap: open,
                                child: Center(
                                  // 沒有篩選是線條，有篩選是實心圈（照 iOS filterIcon）
                                  child: Icon(
                                    filtered
                                        ? SFIcons
                                              .lineHorizontal3DecreaseCircleFill
                                        : CupertinoIcons
                                              .line_horizontal_3_decrease,
                                    size: F.title3,
                                    color: accent,
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // 單字索引列在頂列下面（照 iOS），點選直接跳字
            // 內容從頂列下面 74 開始（照 iOS：安全區上方讓出 70，再加 4）
            if (_feed.isNotEmpty) ...[
              const SizedBox(height: 16),
              _ribbonBar(p, margin),
              const SizedBox(height: 10),
            ],
            Expanded(
              child: _feed.isEmpty
                  ? const Center(
                      child: EmptyState(
                        '沒有符合的單字',
                        icon: SFIcons.lineHorizontal3DecreaseCircle,
                        message: '請調整篩選條件或選擇其他字庫。',
                      ),
                    )
                  : _specimen(p, margin),
            ),
            if (_feed.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  '${grouped(_index + 1)} / ${grouped(_feed.length)}',
                  style: ts(F.cap, w: w7, c: p.sec).copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            SizedBox(height: BottomInset.of(context) - 4),
          ],
        ),
      ),
    );
  }
}

class ExploreCard extends StatefulWidget {
  const ExploreCard({
    super.key,
    required this.entry,
    required this.isSaved,
    required this.canPrev,
    required this.canNext,
    required this.onPrev,
    required this.onNext,
    required this.onToggle,
    required this.onList,
    required this.onLookup,
  });
  final DictEntry entry;
  final bool isSaved, canPrev, canNext;
  final VoidCallback onPrev, onNext, onToggle, onList;
  final ValueChanged<String> onLookup;
  @override
  State<ExploreCard> createState() => _ExploreCardState();
}

class _ExploreCardState extends State<ExploreCard> {
  Widget _example(Palette p) {
    final e = widget.entry;
    final s = AppSettings.shared;
    return QuoteBlock(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (e.ex.isNotEmpty) ...[
            TappableSentence(
              sentence: e.ex,
              highlight: e.w,
              style: ts(F.title3, w: w5),
              onTap: widget.onLookup,
            ),
            if (s.showTranslation && e.exZh.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(e.exZh, style: ts(F.sub, c: p.sec)),
            ],
          ] else if (e.def.isNotEmpty)
            TappableSentence(
              sentence: e.def,
              style: ts(F.sub, c: p.sec),
              onTap: widget.onLookup,
            ),
          if (e.ex.isEmpty && CloudAI.available)
            _CloudExample(entry: e, onLookup: widget.onLookup),
          if (e.alt.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('也寫作：${e.alt.join(', ')}', style: ts(F.cap, c: p.sec)),
          ],
        ],
      ),
    );
  }

  Widget _similar(Palette p) {
    final e = widget.entry;
    final similar = Dict.similar(e.w, e.zh, e.pos);
    if (similar.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '相似字詞',
          style: ts(F.cap, w: w7, c: p.sec),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            // 意思挑跟這個字相符的那一個（照 iOS matchingMeaning），不一律拿第一個
            ...similar.map((s) {
              final meaning = Dict.matchingMeaning(s, e.zh);
              return Tap(
                label: '${s.w}，$meaning',
                onTap: () => widget.onLookup(s.w),
                card: (shift) => Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: inkDecoration(p, radius: 20, shift: shift),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      RowWord(
                        s.w,
                        style: ts(F.sub, w: w6, c: p.ink),
                        after: s.pos.isEmpty ? null : PosChip(text: s.pos),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          meaning,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ts(F.cap, c: p.sec),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ),
      ],
    );
  }

  Widget _tags(Palette p) {
    final e = widget.entry;
    final saved = widget.isSaved;
    return Row(
      children: [
        Expanded(
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (e.lv.isNotEmpty && e.lv != '—')
                CardTag(levelLabel(e.lv), color: p.onAccent, fill: p.accent),
              if (e.pos.isNotEmpty) CardPosTag(e.pos),
              ExamYearsTag(term: e.w, onCard: true),
            ],
          ),
        ),
        if (saved)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(SFIcons.bookmarkFill, size: 13, color: p.accent),
              const SizedBox(width: 3),
              Text(
                '已收藏',
                style: ts(F.cap, w: w7, c: p.accent),
              ),
            ],
          ),
        // 加入清單：移到標籤列右邊，底部給上一張／收藏／下一張
        Tap(
          label: '加入清單',
          onTap: widget.onList,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 2, 0, 2),
            child: Icon(SFIcons.folderBadgePlus, size: F.body, color: p.accent),
          ),
        ),
      ],
    );
  }

  Widget _body(Palette p) {
    final e = widget.entry;
    // 內容放不下時（字放大、手機橫向）只有中間捲動，標籤和按鈕不動
    return SingleChildScrollView(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 56,
            width: double.infinity,
            // 照 iOS：42 pt semibold，放不下就縮
            child: FitText(e.w, style: ts(42, w: w6)),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              SpeakButton(e.w, size: F.sub),
              const SizedBox(width: 8),
              if (AppSettings.shared.exploreShowIPA && e.ipa.isNotEmpty)
                Expanded(
                  child: Text('/${e.ipa}/', style: ts(F.sub, c: p.sec)),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            e.zh.take(3).join('；'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: ts(F.title2, w: w6),
          ),
          const SizedBox(height: 14),
          _example(p),
          const SizedBox(height: 14),
          _similar(p),
        ],
      ),
    );
  }

  Widget _actions(Palette p) {
    final saved = widget.isSaved;
    return Row(
      children: [
        _navButton(
          p,
          SFIcons.chevronLeft,
          '上一個單字',
          widget.canPrev,
          widget.onPrev,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: PillButton(
            label: saved ? '從我的單字移除' : '加入我的單字',
            icon: saved ? SFIcons.bookmarkSlash : SFIcons.bookmarkFill,
            fill: saved ? null : p.accent,
            fg: saved ? null : p.onAccent,
            height: 52,
            onTap: widget.onToggle,
          ),
        ),
        const SizedBox(width: 10),
        _navButton(
          p,
          SFIcons.chevronRight,
          '下一個單字',
          widget.canNext,
          widget.onNext,
        ),
      ],
    );
  }

  Widget _navButton(
    Palette p,
    IconData icon,
    String label,
    bool enabled,
    VoidCallback onTap,
  ) => Opacity(
    opacity: enabled ? 1 : .35,
    // 照 iOS：52 的圓（PillButtonStyle 寬高都是 52），箭頭是 headline semibold
    child: InkPress(
      onTap: enabled ? onTap : null,
      label: label,
      fill: p.card,
      radius: 26,
      child: SizedBox(
        width: 52,
        height: 52,
        child: Center(
          child: Icon(icon, size: F.headline, color: p.accent),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      padding: const EdgeInsets.all(CardTag.cardPadding),
      decoration: inkDecoration(p, radius: Radii.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _tags(p),
          const SizedBox(height: 14),
          // 內容放不下時只有中間捲動，標籤和按鈕不動（照 iOS 的 ViewThatFits）
          Expanded(child: _body(p)),
          const SizedBox(height: 14),
          _actions(p),
        ],
      ),
    );
  }
}

/// Pro：字典沒有例句的字，請雲端 AI 寫一句（按了才問，不會在背景用掉額度）
class _CloudExample extends StatefulWidget {
  const _CloudExample({required this.entry, required this.onLookup});
  final DictEntry entry;
  final ValueChanged<String> onLookup;
  @override
  State<_CloudExample> createState() => _CloudExampleState();
}

class _CloudExampleState extends State<_CloudExample> {
  ({String en, String zh})? _ex;
  bool _busy = false;
  String? _error;

  Future<void> _ask() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await CloudAI.example(widget.entry);
      if (mounted) {
        setState(() => r == null ? _error = 'AI 未能產生合適的例句，請再試一次' : _ex = r);
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final ex = _ex;
    if (ex != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TappableSentence(
              sentence: ex.en,
              highlight: widget.entry.w,
              style: ts(F.body, w: w5),
              onTap: widget.onLookup,
            ),
            if (AppSettings.shared.showTranslation) ...[
              const SizedBox(height: 6),
              Text(ex.zh, style: ts(F.sub, c: p.sec)),
            ],
            const SizedBox(height: 4),
            Text('AI 例句', style: ts(F.cap, c: p.ter)),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Tap(
            onTap: _busy ? null : _ask,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(SFIcons.sparkles, size: 18, color: p.accent),
                const SizedBox(width: 6),
                Text(
                  _busy ? '正在產生例句…' : 'AI 寫一句例句',
                  style: ts(F.sub, w: w6, c: p.accent),
                ),
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 4),
            Text(_error!, style: ts(F.cap, c: p.sec)),
          ],
        ],
      ),
    );
  }
}
