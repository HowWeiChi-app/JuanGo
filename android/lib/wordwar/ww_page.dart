// 字庫戰爭畫面（簡化版）：關卡選擇、投資策略、商店答題招募、擺位與裝備、遭遇事件、戰鬥結算與詳情
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../dictionary.dart';
import '../models.dart';
import '../questions.dart';
import '../theme.dart';
import 'ww_board.dart';
import 'ww_data.dart';
import 'ww_engine.dart';
import 'ww_replay.dart';
import 'ww_run.dart';
import 'ww_spot.dart';
import 'ww_update.dart';

const _posName = {'v': '動詞', 'n': '名詞', 'a': '形容詞', 'd': '副詞', '': '—'};

class WordWarPage extends StatefulWidget {
  const WordWarPage({super.key});
  @override
  State<WordWarPage> createState() => _WordWarPageState();
}

class _WordWarPageState extends State<WordWarPage> {
  WWRules? rules;
  WordWarRun? run;
  SharedPreferences? prefs;
  int progress = 0, tier = 1;
  bool lessonDone = false, tipBusy = false;
  Set<String> seen = {};
  final kHud = GlobalKey(), kField = GlobalKey(), kShop = GlobalKey(), kGear = GlobalKey(), kGo = GlobalKey();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final raw = await DefaultAssetBundleX.rules(context);
    prefs = await SharedPreferences.getInstance();
    await WWUpdate.loadLocal();
    rules = WWBalance.pack?.rules ?? WWRules(jsonDecode(raw));
    offer = await WWUpdate.check();
    progress = prefs!.getInt('wordwar.progress') ?? 0;
    lessonDone = prefs!.getBool('wordwar.lessonDone') ?? false;
    seen = (prefs!.getStringList('wordwar.seenTips') ?? []).toSet();
    tier = WWStage.at(progress.clamp(0, WWStage.all.length - 1)).tier;
    final s = prefs!.getString('wordwar.run');
    if (s != null) {
      try {
        run = WordWarRun.fromJson(jsonDecode(s))..purgeUnknown();
      } catch (_) {}
    }
    if (mounted) setState(() {});
  }

  WWOffer2? offer;
  bool loading = false, failed = false;

  void _save() {
    if (run == null || run!.cleared != null) {
      prefs?.remove('wordwar.run');
    } else {
      prefs?.setString('wordwar.run', jsonEncode(run!.toJson()));
    }
  }

  void _act(void Function(WordWarRun r) f) {
    setState(() => f(run!));
    _save();
  }

  void _newRun(int i, {bool lesson = false}) {
    final stage = WWStage.at(i);
    final words = <WWWord>[
      for (final lv in stage.levelsList)
        for (final e in Dict.entriesOfLevel(lv))
          if (!e.w.contains(' ') && e.zh.isNotEmpty) WWWord(e.w, e.pos, int.parse(lv))
    ];
    final r = WordWarRun(rules!, stage.difficulty, words, DateTime.now().microsecondsSinceEpoch);
    r.setUp(i);
    if (lesson) {
      r.lesson = true;
      r.affixes = null;
      r.gold = r.gold > 20 ? r.gold : 20;
    }
    setState(() => run = r);
    _save();
  }

  void _markSeen(String id) {
    seen.add(id);
    prefs?.setStringList('wordwar.seenTips', seen.toList());
  }

  /// 教學關：第一次遇到的東西各講一次
  Future<void> _tips() async {
    final r = run;
    if (tipBusy || r == null || r.lesson != true || r.cleared != null || offer != null || !mounted) return;
    tipBusy = true;
    try {
      if (r.picksLeft <= 0 && r.supplyOffer == null && r.tacticOffer == null && !seen.contains('intro') && kHud.currentContext != null) {
        _markSeen('intro');
        await showSpotlight(context, [
          WWSpotStep('hud', '生命・金幣・商店等級', '生命歸零就失敗。金幣用來買角色、裝備和刷新。', kHud),
          WWSpotStep('field', '場上・後台・備戰席', '點空格選單字放進去：場上的出戰、後台的支援，備戰席放待命的。點單字看詳情。', kField),
          WWSpotStep('shop', '商店', '買新角色、把重複的升星，也能刷新、鎖定或升級商店。', kShop),
          WWSpotStep('go', '開戰', '準備好就按開戰，打完會結算金幣和生命。', kGo),
        ]);
        return;
      }
      final kind = const {0: 'reward', 3: 'reward', 7: 'reward', 11: 'reward', 1: 'battle', 5: 'battle', 9: 'battle', 2: 'event', 6: 'event', 10: 'event', 4: 'boss', 8: 'boss', 12: 'boss'}[r.node] ?? 'battle';
      final calm = r.supplyOffer == null && r.tacticOffer == null && r.picksLeft == 0;
      final all = <(String, String, String)>[
        (r.picksLeft > 0 ? 'pick' : '', '投資環境', '每個階段開始先選投資環境，它會改變整個階段的規則。選好就不能換，高階要選兩個。'),
        (r.tacticOffer != null ? 'tactic' : '', '投資策略', '遭遇節點前會三選一：有的立刻給金幣、補血，有的讓之後某場更強。'),
        (r.supplyOffer != null ? 'supply' : '', '補給 3 選 1', '每次選一組同時拿到角色和裝備。已有的角色再拿會升星。'),
        (calm && kind == 'reward' ? 'reward' : '', '獎勵關', '要打一場，但輸了也不扣生命。打贏才拿額外金幣，趁這時候買角色、升星、整理隊伍。'),
        (calm && kind == 'battle' ? 'battle' : '', '戰鬥', '按開戰後自動對打，每個回合依行動條出手。打贏拿金幣，輸了扣生命。有些戰鬥分兩波。'),
        (calm && kind == 'event' ? 'event' : '', '遭遇事件', '打倒夠多敵人就算達標，沒達標扣生命。這裡的敵人比一般戰鬥更強。'),
        (calm && kind == 'boss' ? 'boss' : '', '頭目', '每個位面最後一關，血量和傷害都高，還會分擔傷害。打贏才能進下一個位面。'),
      ];
      if (!seen.contains('intro') && r.picksLeft <= 0 && calm) return;
      for (final t in all) {
        if (t.$1.isEmpty || seen.contains(t.$1)) continue;
        _markSeen(t.$1);
        await showDialog(context: context, builder: (c) => AlertDialog(title: Text(t.$2), content: Text(t.$3), actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('知道了'))]));
        break;
      }
    } finally {
      tipBusy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => _tips());
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: p.bg,
        title: Text(run == null ? '字庫戰爭' : WWStage.at(run!.stage ?? 0).title),
        actions: [
          if (run == null) TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WWBoardPage())), child: const Text('排行')),
          if (run != null)
            TextButton(
                onPressed: () => setState(() {
                      if (run!.lesson == true) { lessonDone = true; prefs?.setBool('wordwar.lessonDone', true); }
                      run = null;
                      _save();
                      prefs?.remove('wordwar.run');
                    }),
                child: const Text('放棄')),
        ],
      ),
      body: rules == null ? const Center(child: CircularProgressIndicator()) : offer != null ? _gate(p) : run == null ? _picker(p) : _runView(p),
    );
  }

  // 有新版就一定要下載才能玩
  Widget _gate(Palette p) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.download_for_offline_rounded, size: 52, color: p.accent),
            const SizedBox(height: 12),
            const Text('要先下載遊戲更新', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(offer!.message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            if (loading)
              const CircularProgressIndicator()
            else
              FilledButton(
                onPressed: () async {
                  setState(() => loading = true);
                  final ok = await WWUpdate.download();
                  if (!mounted) return;
                  if (ok) {
                    final raw = await DefaultAssetBundleX.rules(context);
                    rules = WWBalance.pack?.rules ?? WWRules(jsonDecode(raw));
                    progress = prefs!.getInt('wordwar.progress') ?? 0;
                    offer = null;
                  }
                  setState(() { loading = false; failed = !ok; });
                },
                child: Text(failed ? '下載失敗，重試' : '下載'),
              ),
          ]),
        ),
      );

  // ───── 關卡選擇 ─────
  Widget _picker(Palette p) {
    final all = WWStage.all;
    return ListView(padding: const EdgeInsets.all(16), children: [
      SegmentedButton<int>(
        segments: [for (var t = 1; t <= 6; t++) ButtonSegment(value: t, label: Text('J$t'))],
        selected: {tier},
        onSelectionChanged: (s) => setState(() => tier = s.first),
      ),
      const SizedBox(height: 14),
      GridView.count(
        crossAxisCount: 4,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        children: [
          for (var i = 0; i < all.length; i++)
            if (all[i].tier == tier)
              Opacity(
                opacity: i <= progress ? 1 : .4,
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: i <= progress ? () => _newRun(i) : null,
                  child: Container(
                    decoration: BoxDecoration(color: p.accent.withValues(alpha: all[i].promotion ? .35 : .12), borderRadius: BorderRadius.circular(18)),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(all[i].promotion ? '晉升賽' : '${all[i].tier}-${all[i].floor}', style: const TextStyle(fontWeight: FontWeight.bold)),
                      Icon(i < progress ? Icons.check : i <= progress ? Icons.play_arrow : Icons.lock, size: 16),
                    ]),
                  ),
                ),
              ),
        ],
      ),
    ]);
  }

  // ───── 一局 ─────
  Widget _runView(Palette p) {
    final r = run!, rl = rules!;
    if (r.cleared != null) return _end(p);
    if (r.picksLeft > 0) return _strategyPick(p);
    if (r.supplyOffer != null) return _supply(p);
    if (r.tacticOffer != null) return _tactic(p);
    if (WordWarRun.eventNodes.contains(r.node) && r.visited != r.node && rl.nodes[r.node] == 'encounter' && r.tacticDone?.contains(r.node) == true) {
      return _encounter(p);
    }
    return _shop(p);
  }

  Widget _optionList(Palette p, String title, List<Widget> kids) => ListView(padding: const EdgeInsets.all(16), children: [
        Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        ...kids,
      ]);

  Widget _card(Palette p, String title, String? sub, VoidCallback? onTap, {bool selected = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: p.card,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Opacity(
              opacity: onTap == null ? .4 : 1,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: selected ? BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: p.accent, width: 3)) : null,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  if (sub != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(sub)),
                ]),
              ),
            ),
          ),
        ),
      );

  Widget _strategyPick(Palette p) {
    final r = run!;
    final opts = WWStrategy.allCases.where((s) => !(r.strategies ?? []).contains(s)).toList();
    return _optionList(p, '選擇投資策略${r.picksLeft > 1 ? '（選 ${r.picksLeft} 個）' : ''}', [
      for (final s in opts) _card(p, WWStrategy.title(s).split('：').first, WWStrategy.title(s).contains('：') ? WWStrategy.title(s).split('：').skip(1).join('：') : null, () => _act((r) => r.choose(s, rules!))),
    ]);
  }

  Widget _supply(Palette p) {
    final r = run!;
    return _optionList(p, '補給：選一份', [
      for (final s in r.supplyOffer!)
        _card(p, '${s.term}${s.owned ? '（已有）' : ''} ＋ ${WWItem.name(s.item)}', WWItem.effect(s.item), () => _act((r) => r.takeSupply(s, rules!))),
    ]);
  }

  Widget _tactic(Palette p) {
    final r = run!;
    return _optionList(p, '投資策略：三選一', [
      for (final t in r.tacticOffer!) _card(p, WWTactic.text(t, r.node), null, () => _act((r) => r.takeTactic(t))),
      TextButton(
          onPressed: r.rerolled == 'tactic-${r.node}' ? null : () => _act((r) { r.rerolled = 'tactic-${r.node}'; r.rerollTactic(); }),
          child: const Text('刷新一次')),
    ]);
  }

  Widget _encounter(Palette p) {
    final r = run!, rl = rules!;
    final ev = ((const {2: 0, 6: 1}[r.node] ?? 2) + (r.rerolled == 'event-${r.node}' ? 1 : 0)) % 3;
    final bet = WWBalance.i('betCost');
    final rest = _card(p, '野外休息：生命 +${WWBalance.i('restHeal')}'.split('：').first, '生命 +${WWBalance.i('restHeal')}',
        r.health >= r.maxHealth ? null : () => _act((r) { r.health = [r.maxHealth, r.health + WWBalance.i('restHeal')].reduce((a, b) => a < b ? a : b); r.visited = r.node; }));
    final scrap = _card(p, '路邊拾荒', '金幣 +${WWBalance.i('scrapGold')}', () => _act((r) { r.gold += WWBalance.i('scrapGold'); r.visited = r.node; }));
    final kids = ev == 0
        ? [
            _card(p, '拼寫賭局', '押 $bet 金幣，答對拿回 ${WWBalance.i('betPrize')}', r.gold < bet ? null : () async {
              _act((r) => r.gold -= bet);
              final ok = await _quiz(r.pool[r.rng.nextInt(r.pool.length)].term);
              _act((r) => r.betGold(ok));
            }),
            _card(p, '免費換卡', '下次刷新免費', () => _act((r) => r.freeSwap())),
            _card(p, '以血換錢', '生命 -${WWBalance.i('bloodHealth')}，金幣 +${WWBalance.i('bloodGold')}', r.health <= WWBalance.i('bloodHealth') ? null : () => _act((r) => r.bloodForGold())),
          ]
        : ev == 1
            ? [
                _card(p, '詞源祭壇', '獻祭 ${r.sacrifice ?? '—'}，得裝備和 ${WWBalance.i('altarGold')} 金幣', r.recruited.length < 2 ? null : () => _act((r) => r.offerUp())),
                rest,
                scrap
              ]
            : [
                _card(p, '高風險對賭', '答對得神話之書，答錯生命 -${WWBalance.i('gambleLoss')}', () async {
                  final ok = await _quiz(r.pool[r.rng.nextInt(r.pool.length)].term);
                  _act((r) => r.gamble(ok, rl));
                }),
                rest,
                scrap
              ];
    return _optionList(p, '遭遇事件', [
      ...kids,
      TextButton(
          onPressed: r.rerolled == 'event-${r.node}' ? null : () => _act((r) => r.rerolled = 'event-${r.node}'),
          child: const Text('換一個事件')),
      TextButton(onPressed: () => _act((r) => r.skipEncounter()), child: const Text('略過')),
    ]);
  }

  // ───── 商店 ─────
  Widget _shop(Palette p) {
    final r = run!, rl = rules!;
    final nodeKind = rl.nodes[r.node];
    final name = const {'reward': '獎勵關', 'battle': '戰鬥', 'encounter': '遭遇事件'}[nodeKind]!;
    return ListView(padding: const EdgeInsets.all(14), children: [
      Wrap(key: kHud, spacing: 12, runSpacing: 4, children: [
        Text('${wwNodeLabel(r.node)} $name', style: const TextStyle(fontWeight: FontWeight.bold)),
        Text('金幣 ${r.gold}'),
        Text('生命 ${r.health}/${r.maxHealth}'),
        Text('商店 Lv.${r.level}'),
        if (r.upgradeCost(rl) != null) Text('經驗 ${r.xp ?? 0}/${r.xpNeed(rl)}'),
      ]),
      if ((r.affixes ?? []).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('詞條：${r.affixes!.map(wwAffixTitle).join('；')}', style: TextStyle(color: p.sec, fontSize: 12))),
      TextButton(onPressed: _waves, child: const Text('查看敵人波次')),
      const SizedBox(height: 4),
      Row(children: [
        FilledButton.tonal(onPressed: r.upgradeCost(rl) != null && r.gold >= r.upgradeCost(rl)! ? () => _act((r) => r.upgrade(rl)) : null, child: Text('升級 ${r.upgradeCost(rl) ?? '—'}')),
        const SizedBox(width: 8),
        FilledButton.tonal(onPressed: r.gold >= r.refreshPrice(rl) && !r.locked ? () => _act((r) => r.refresh(rl)) : null, child: Text('刷新 ${r.refreshPrice(rl)}')),
        const SizedBox(width: 8),
        FilterChip(label: const Text('鎖定'), selected: r.locked, onSelected: (v) => _act((r) => r.locked = v)),
      ]),
      const SizedBox(height: 10),
      SizedBox(
        key: kShop,
        height: 108,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final o in r.shelf) _offer(p, o),
          if (r.shopItem != null)
            _tile(p, '${WWItem.name(r.shopItem!)}\n${WWItem.price(r.shopItem!)} 金', WWItem.effect(r.shopItem!), r.gold >= WWItem.price(r.shopItem!) ? () => _act((r) => r.buyItem(rl)) : null),
        ]),
      ),
      const SizedBox(height: 12),
      Column(key: kField, crossAxisAlignment: CrossAxisAlignment.start, children: [_zone(p, '場上', 0), _zone(p, '後台', 1), _zone(p, '備戰席', 2)]),
      if (r.bag.isNotEmpty) ...[
        SizedBox(key: kGear, height: 8),
        const Text('背包（點裝備，再選角色）', style: TextStyle(fontWeight: FontWeight.bold)),
        Wrap(spacing: 8, children: [for (var i = 0; i < r.bag.length; i++) ActionChip(label: Text(WWItem.name(r.bag[i])), onPressed: () => _equipDialog(r.bag[i]))]),
      ],
      const SizedBox(height: 16),
      FilledButton(key: kGo, onPressed: r.team(rl).isEmpty && nodeKind != 'encounter' ? null : _go, child: Text(nodeKind == 'encounter' ? '繼續' : '出發')),
    ]);
  }

  void _waves() {
    final r = run!;
    final foes = r.foes();
    final waves = <int, List<WWUnit>>{};
    for (final u in foes) {
      waves.putIfAbsent(u.wave, () => []).add(u);
    }
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${wwNodeLabel(r.node)} 敵人'),
        content: SingleChildScrollView(
          child: foes.isEmpty
              ? const Text('這一關沒有敵人')
              : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  for (final e in waves.entries) ...[
                    Text('第 ${e.key + 1} 波', style: const TextStyle(fontWeight: FontWeight.bold)),
                    for (final u in e.value)
                      Text('${u.name}　血 ${(u.hp / WWBattle.scale).round()}　攻 ${(u.atk / WWBattle.scale).round()}　被${_posName[u.weak]}打延後、被${_posName[u.eager]}打提前', style: const TextStyle(fontSize: 12)),
                  ],
                ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('好'))],
      ),
    );
  }

  Widget _tile(Palette p, String title, String sub, VoidCallback? tap) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Opacity(
          opacity: tap == null ? .4 : 1,
          child: InkWell(
            onTap: tap,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              width: 128,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(14)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 2),
                Expanded(child: Text(sub, style: TextStyle(fontSize: 11, color: p.sec), overflow: TextOverflow.fade)),
              ]),
            ),
          ),
        ),
      );

  Widget _offer(Palette p, WWOffer o) {
    final r = run!, rl = rules!;
    if (o.sold == true) return _tile(p, '—', '已售出或答錯', null);
    final w = r.word(o.term);
    final can = r.gold >= rl.price(o.cost) && (!r.needsRoom(o, rl) || r.hasRoom(rl));
    return _tile(p, '${o.term}${o.isNew ? '' : '（升星）'}\n${rl.price(o.cost)} 金・J${o.cost}', '${w?.pos ?? ''} ${wwPostName(wwPost(o.term))}', can ? () async {
      if (!r.buy(o, rl)) return;
      setState(() {});
      final ok = await _quiz(o.term);
      _act((r) => r.answer(o, ok, rl));
    } : null);
  }

  Widget _zone(Palette p, String title, int z) {
    final r = run!, rl = rules!;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('$title ${r.count(z)}/${r.capacity(z, rl)}', style: const TextStyle(fontWeight: FontWeight.bold)),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (var s = 0; s < r.capacity(z, rl); s++)
            Builder(builder: (c) {
              final t = r.occupant(z, s);
              final u = t == null ? null : r.unit(t, rl);
              return InkWell(
                onTap: () => t == null ? _placeHere(z, s) : _unitSheet(t),
                child: Container(
                  width: 76,
                  height: 64,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.separator)),
                  child: u == null
                      ? const Icon(Icons.add, size: 16)
                      : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Text(u.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12), overflow: TextOverflow.ellipsis),
                          Text('${'★' * u.star} ${_posName[u.pos]}${r.gear(t!).isEmpty ? '' : ' +${r.gear(t).length}'}', style: TextStyle(fontSize: 10, color: p.sec)),
                        ]),
                ),
              );
            }),
        ]),
      ]),
    );
  }

  void _placeHere(int z, int s) {
    final r = run!, rl = rules!;
    final cand = r.recruited.where((t) => r.zone(t) != z && r.canPlace(t, z, s)).toList();
    if (cand.isEmpty) return;
    showModalBottomSheet(context: context, builder: (c) => ListView(children: [
      for (final t in cand) ListTile(title: Text(t), subtitle: Text('${wwPostName(wwPost(t))}'), onTap: () { Navigator.pop(c); _act((r) => r.place(t, z, s, rl)); }),
    ]));
  }

  void _unitSheet(String t) {
    final r = run!, rl = rules!;
    final u = r.unit(t, rl)!;
    showModalBottomSheet(context: context, builder: (c) => ListView(padding: const EdgeInsets.all(16), children: [
      Text('${u.name}　${'★' * u.star}　${_posName[u.pos]}　${wwPostName(wwPost(t))}${wwPuller(t) ? '　拉條手' : ''}', style: const TextStyle(fontWeight: FontWeight.bold)),
      Text('攻 ${(u.atk / WWBattle.scale).round()}　速 ${u.spd.round()}　血 ${(u.hp / WWBattle.scale).round()}　暴擊 ${(u.crit * 100).round()}%　連擊 ${(u.combo * 100).round()}%'),
      for (final g in r.gear(t)) Text('・${WWItem.name(g)}：${WWItem.effect(g)}'),
      const SizedBox(height: 8),
      Wrap(spacing: 8, children: [
        if (r.gear(t).isNotEmpty) OutlinedButton(onPressed: () { Navigator.pop(c); _act((r) => r.unequip(t)); }, child: const Text('卸下裝備')),
        if (r.spares(t, rl) > 0) OutlinedButton(onPressed: () { Navigator.pop(c); _act((r) => r.sellSpare(t, rl)); }, child: Text('賣備卡 ${r.sparePrice(t, rl)}')),
        OutlinedButton(onPressed: () { Navigator.pop(c); _act((r) => r.sell(t, rl)); }, child: Text('賣出 ${r.sellPrice(t, rl)}')),
      ]),
    ]));
  }

  void _equipDialog(String item) {
    final r = run!, rl = rules!;
    showModalBottomSheet(context: context, builder: (c) => ListView(children: [
      ListTile(title: Text(WWItem.name(item)), subtitle: Text(WWItem.effect(item))),
      for (final t in r.recruited) ListTile(title: Text(t), enabled: r.gear(t).length < r.slots(t, rl), onTap: () { Navigator.pop(c); _act((r) => r.equip(item, t, rl)); }),
    ]));
  }

  // ───── 答題：英翻中、中翻英、克漏字（有備用例句就輪流用），已有的角色混進選項 ─────
  Future<bool> _quiz(String term) async {
    final e = Dict.lookup(term);
    if (e == null) return true;
    final r = run!;
    final types = [QType.enToZh, QType.zhToEn, if (e.ex.isNotEmpty) QType.cloze];
    final type = types[r.pickType(term, List.generate(types.length, (i) => i))];
    final w = Word.fromEntry(e, meanings: e.zh);
    // 克漏字：第一句和另一句（ex2）輪流
    final used = r.askLog?[term]?.length ?? 0;
    if (e.ex2.isNotEmpty && used.isEven) {
      w.example = e.ex2;
      w.exampleZh = e.ex2Zh;
    }
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => Dialog.fullscreen(
        child: SafeArea(
          child: ChoiceQuestion(
            word: w,
            type: type,
            team: r.recruited,
            maxMeanings: 2,
            canUndo: false,
            onUndo: () {},
            onGrade: (g) => Navigator.pop(c, g == Grade.good),
          ),
        ),
      ),
    );
    return ok ?? false;
  }

  // ───── 出發：戰鬥與結算 ─────
  Future<void> _go() async {
    final r = run!, rl = rules!;
    final kind = rl.nodes[r.node];
    if (kind == 'encounter' && r.tacticDone?.contains(r.node) != true && r.tacticOffer == null) {
      // 沒有事件可選時直接前進
    }
    final tm = r.team(rl), fo = r.foes(), sp = r.units(1, rl);
    final names = <String>[...tm.map((u) => u.name), ...fo.map((u) => u.name), ...sp.map((u) => u.name)];
    final maxes = <double>[...tm.map((u) => u.hp), ...fo.map((u) => u.hp), ...sp.map((u) => u.hp)];
    final shape = [tm.length, fo.length];
    WWResult? res;
    setState(() => res = r.advance(rl));
    _save();
    final cleared = r.cleared;
    if (cleared == true && r.lesson != true) {
      final i = r.stage ?? 0;
      final g = WWStage.grade(r.health, true);
      final next = WWStage.unlockedAfter(i, g.$2);
      if (next > progress) {
        progress = next;
        prefs?.setInt('wordwar.progress', progress);
      }
    }
    if (res == null || !mounted) return;
    await showDialog(context: context, builder: (c) => _resultDialog(c, res!, names, maxes, shape));
    if (mounted) setState(() {});
  }

  Widget _resultDialog(BuildContext c, WWResult res, List<String> names, List<double> maxes, List<int> shape) {
    final title = kindTitle(res);
    return AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('出手 ${res.actions} 次　敵人剩 ${res.survivors}${res.progress == null ? '' : '　進度 ${(res.progress! * 100).round()}%'}'),
          Text('生命 ${res.health}（${res.healthChange >= 0 ? '+' : ''}${res.healthChange}）'),
          for (final i in res.income) Text('${i.$1} +${i.$2}'),
          const Divider(),
          SizedBox(width: double.maxFinite, child: WWReplay(result: res, names: names, maxHp: maxes, teamCount: shape[0], foeCount: shape[1])),
          const Divider(),
          const Text('戰鬥詳情', style: TextStyle(fontWeight: FontWeight.bold)),
          for (final h in res.hits.take(120))
            Text('${_n(names, h.src)} → ${_n(names, h.dst)}　${h.amount == 0 ? '' : h.amount}${h.crit ? ' 暴擊' : ''}${h.lucky ? ' 幸運' : ''}${h.note != null ? ' ${h.note}' : ''}${h.shift != null ? ' ${h.shift}' : ''}', style: const TextStyle(fontSize: 11)),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('繼續'))],
    );
  }

  String kindTitle(WWResult r) => r.win ? '勝利' : '戰敗';
  String _n(List<String> n, int i) => i < n.length ? n[i] : '羈絆';

  Widget _end(Palette p) {
    final r = run!;
    final g = WWStage.grade(r.health, r.cleared == true);
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(r.lesson == true ? '教學完成' : r.cleared == true ? '通關！' : '挑戰失敗', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
        Text('評級 ${g.$1}　剩餘生命 ${r.health}'),
        const SizedBox(height: 16),
        FilledButton(onPressed: () { if (r.lesson == true) { lessonDone = true; prefs?.setBool('wordwar.lessonDone', true); } setState(() => run = null); _save(); prefs?.remove('wordwar.run'); }, child: const Text('回關卡')),
      ]),
    );
  }
}

extension on WWStage {
  List<String> get levelsList => const ['1', '2', '3', '4', '5', '6'];
}

class DefaultAssetBundleX {
  static Future<String> rules(BuildContext c) => DefaultAssetBundle.of(c).loadString('assets/wordwar_rules.json');
}
