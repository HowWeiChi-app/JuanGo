// 探索：一次一張字卡，左右滑換字，點兩下收藏。排版照 iOS 版 ExploreTab。

import 'package:material_ui/material_ui.dart';

import 'ink.dart';
import 'morph_menu.dart';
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
import 'widgets.dart';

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

  @override
  void initState() {
    super.initState();
    _rebuild();
  }

  void _rebuild() {
    var pool = Dict.entriesOfDeck(_deck);
    if (_levels.isNotEmpty)
      pool = pool.where((e) => _levels.contains(e.lv)).toList();
    if (_pos != null)
      pool = pool.where((e) => e.posTags.contains(_pos)).toList();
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
        subtitle: '${Dict.entriesOfDeck(d).length} 個單字・${d.subtitle}',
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
          keepOpen: true,
          onTap: () => _update(() {
            _levels.clear();
            _pos = null;
          }),
        ),
    ];
  }

  void _go(int next) {
    if (next < 0 || next >= _feed.length) return;
    setState(() => _index = next);
    // 索引帶大致捲到新的字（字寬不一，只是近似）
    if (_ribbon.hasClients) {
      final max = _ribbon.position.maxScrollExtent;
      _ribbon.animateTo(
        (next * 80.0 - 120).clamp(0.0, max),
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
    _speak(_feed[next]);
  }

  /// 單字標本：一次一張，左右滑或按箭頭換字
  Widget _specimen(Palette p) {
    final i = _index.clamp(0, _feed.length - 1);
    final e = _feed[i];
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v < -300) _go(i + 1);
        if (v > 300) _go(i - 1);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: ExploreCard(
          key: ValueKey(e.w),
          entry: e,
          isSaved: _store.word(e.w)?.inMyWords ?? false,
          canPrev: i > 0,
          canNext: i + 1 < _feed.length,
          onPrev: () => _go(i - 1),
          onNext: () => _go(i + 1),
          onToggle: () => _toggle(e),
          onList: () => showAddToList(context, (list) {
            _store.add(
              e,
              list: list,
              myWords: list == null || (_store.word(e.w)?.inMyWords ?? false),
            );
          }),
          onLookup: (t) => showWordConfirm(context, t),
        ),
      ),
    );
  }

  /// 底部單字索引帶：可直接點選跳字，已收藏的字有書籤
  Widget _ribbonBar(Palette p) => SizedBox(
    height: 44,
    child: ListView.separated(
      controller: _ribbon,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      itemCount: _feed.length,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (_, j) {
        final e = _feed[j];
        final selected = j == _index;
        final saved = _store.word(e.w)?.inMyWords ?? false;
        final fg = selected ? p.onAccent : p.ink;
        // 水平列表會把項目的高度撐成整列高（44），所以用 Center 讓膠囊維持 35
        return Center(
          child: PillButton(
            semantic: e.w,
            height: 35,
            fill: selected ? p.accent : p.card,
            onTap: () => _go(j),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(e.w, style: ts(F.sub, w: selected ? w6 : w5, c: fg)),
                if (saved) ...[
                  const SizedBox(width: 4),
                  Icon(
                    Icons.bookmark_rounded,
                    size: 13,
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
    return ListenableBuilder(
      listenable: appData,
      builder: (context, _) => ColoredBox(
        color: p.bg,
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
                    // 字庫：中間的膠囊，點了從膠囊往下長成選單（照 iOS）
                    MorphMenu(
                      // 和右邊的 ownbar 同高（44）、同一套墨線硬陰影與位移空間
                      closedSize: const Size(136 + inkLine, 44 + inkShiftY),
                      chrome: false,
                      anchor: Alignment.topCenter,
                      width: 280,
                      entries: _deckEntries,
                      closed: (c, open) => Padding(
                        padding: const EdgeInsets.only(right: inkLine, bottom: inkShiftY),
                        child: DecoratedBox(
                          decoration: inkDecoration(
                            Palette.of(c),
                            fill: Palette.of(c).card,
                            radius: 22,
                          ),
                          child: Tap(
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
                                      style: ts(F.sub, w: w7),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.unfold_more_rounded,
                                    size: 17,
                                    color: Palette.of(c).sec,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    // 右邊：聲音＋篩選，同一塊膠囊長成篩選選單（照 iOS）
                    Align(
                      alignment: Alignment.centerRight,
                      child: MorphMenu(
                        closedSize: OwnBar.sizeFor(2),
                        chrome: false,
                        anchor: Alignment.topRight,
                        width: 260,
                        entries: _filterEntries,
                        closed: (c, open) {
                          final accent = Palette.of(c).accent;
                          final filtered = _levels.isNotEmpty || _pos != null;
                          return OwnBar(
                            children: [
                              Tap(
                                dim: false,
                                label: _settings.autoSpeak ? '關閉自動唸單字' : '開啟自動唸單字',
                                onTap: () => _settings.update((s) => s.muted = !s.muted),
                                child: Center(
                                  child: Icon(
                                    _settings.autoSpeak ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                                    size: 22,
                                    color: accent,
                                  ),
                                ),
                              ),
                              Tap(
                                dim: false,
                                label: '篩選',
                                onTap: open,
                                child: Center(
                                  child: Icon(
                                    filtered ? Icons.filter_alt_rounded : Icons.filter_list_rounded,
                                    size: 22,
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
            if (_feed.isNotEmpty) ...[
              const SizedBox(height: 14),
              _ribbonBar(p),
              const SizedBox(height: 16),
            ],
            Expanded(
              child: _feed.isEmpty
                  ? const Center(
                      child: EmptyState(
                        '沒有符合的單字',
                        icon: Icons.filter_alt_off_rounded,
                        message: '調整篩選條件或換一個字庫。',
                      ),
                    )
                  : _specimen(p),
            ),
            if (_feed.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '${_index + 1} / ${_fmtCount(_feed.length)}',
                  style: ts(F.sub, w: w6, c: p.ter),
                ),
              ),
            SizedBox(height: BottomInset.of(context) - 4),
          ],
        ),
      ),
    );
  }
}

String _fmtCount(int n) =>
    n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');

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
              style: ts(F.body, w: w5),
              onTap: widget.onLookup,
            ),
            if (s.showTranslation && e.exZh.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(e.exZh, style: ts(F.sub, c: p.sec)),
            ],
          ] else if (e.def.isNotEmpty)
            TappableSentence(
              sentence: e.def,
              style: ts(F.sub),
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
          style: ts(F.cap, w: w7, c: p.ter),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in similar)
              Tap(
                label: '${s.w}，${s.zh.isEmpty ? '' : s.zh.first}',
                onTap: () => widget.onLookup(s.w),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: inkDecoration(p, fill: Color.alphaBlend(p.accent.withValues(alpha: .08), p.card), radius: 20),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        s.w,
                        style: ts(F.sub, w: w6, c: p.ink),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          s.zh.isEmpty ? '' : s.zh.first,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ts(F.cap, c: p.sec),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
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
            children: [
              if (e.lv.isNotEmpty && e.lv != '—')
                DetailTag(levelLabel(e.lv), filled: true),
              if (e.pos.isNotEmpty) DetailTag(e.pos),
              ExamYearsTag(term: e.w),
            ],
          ),
        ),
        if (saved)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bookmark_rounded, size: 15, color: p.accent),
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
            child: Icon(Icons.create_new_folder_rounded, size: 22, color: p.accent),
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
            child: FitText(e.w, style: ts(44, w: w7)),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              SpeakButton(e.w),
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
            style: ts(F.title2, w: w7),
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
        _navButton(p, Icons.chevron_left_rounded, '上一個單字', widget.canPrev, widget.onPrev),
        const SizedBox(width: 10),
        Expanded(
          child: PillButton(
            label: saved ? '從我的單字移除' : '收進我的單字',
            icon: saved
                ? Icons.bookmark_remove_rounded
                : Icons.bookmark_rounded,
            fill: saved ? null : p.accent,
            fg: saved ? null : p.onAccent,
            height: 47,
            onTap: widget.onToggle,
          ),
        ),
        const SizedBox(width: 10),
        _navButton(p, Icons.chevron_right_rounded, '下一個單字', widget.canNext, widget.onNext),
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
    child: CircleBtn(
      icon: icon,
      label: label,
      size: 44,
      onTap: enabled ? onTap : null,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: inkDecoration(p, radius: Radii.section),
      child: Stack(
        alignment: Alignment.center,
        children: [
          LayoutBuilder(
            builder: (context, c) {
              // 手機橫向卡片很矮：按鈕移到右邊，單字才有地方顯示
              final short = c.maxHeight < 260 && c.maxWidth > 420;
              final main = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _tags(p),
                  SizedBox(height: short ? 4 : 14),
                  Expanded(child: _body(p)),
                  if (!short) ...[const SizedBox(height: 14), _actions(p)],
                ],
              );
              if (!short) return main;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(child: main),
                  const SizedBox(width: 14),
                  SizedBox(width: 230, child: _actions(p)),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Pro：字典沒有例句的字，請雲端 AI 寫一句（按了才問，不會在背景用掉每月次數）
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
      if (mounted)
        setState(() => r == null ? _error = 'AI 這次沒寫出合適的句子，再試一次' : _ex = r);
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
                Icon(Icons.auto_awesome_rounded, size: 18, color: p.accent),
                const SizedBox(width: 6),
                Text(
                  _busy ? 'AI 寫例句中…' : 'AI 寫一句例句',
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
