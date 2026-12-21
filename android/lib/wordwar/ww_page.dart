// 字庫戰爭畫面（版面照 iOS WordWarView）：開始畫面、整頁選擇、對局（HUD、節點、戰場、羈絆、商店）、結算
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoSwitch;

import '../ink.dart';
import '../account_page.dart';
import '../cloud.dart';
import '../pro.dart';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../dictionary.dart';
import '../models.dart';
import '../store.dart';
import '../questions.dart';
import '../theme.dart';
import '../widgets.dart';
import 'ww_board.dart';
import 'ww_data.dart';
import 'ww_widgets.dart';
import 'ww_dex.dart';
import 'ww_merge.dart';
import 'ww_engine.dart';
import 'ww_replay.dart';
import 'ww_run.dart';
import 'ww_sync.dart';
import 'ww_spot.dart';
import 'ww_update.dart';
import '../squircle.dart';
import '../sf_icons.dart';

const _posName = {'v': '動', 'n': '名', 'a': '形', 'd': '副', '': '他'};

class _Drag {
  final String? unit, gear;
  final int gearIdx;
  _Drag.unit(this.unit) : gear = null, gearIdx = -1;
  _Drag.gear(this.gear, this.gearIdx) : unit = null;
}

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
  bool lessonDone = false, tipBusy = false, shopOpen = true, announcing = false;
  Set<String> seen = {};
  String? announced, banner;
  int? chosen;
  int foeWave = 0;
  final kHud = GlobalKey(),
      kField = GlobalKey(),
      kShop = GlobalKey(),
      kGear = GlobalKey(),
      kGo = GlobalKey(),
      kTraits = GlobalKey(),
      kTrack = GlobalKey();
  WWOffer2? offer;
  bool loading = false, failed = false;
  bool _serverDown = false; // 開頁連不上伺服器：整頁蓋遮罩（照 iOS WWClockMask），不跳提示框
  bool offline = false; // 連不上伺服器時選的離線模式：不驗時間、不耗場次、不記進度

  WWRules get rl => rules!;

  /// 要登入才能玩；連不上伺服器時的離線練習除外
  bool get needsLogin => !offline && !Cloud.shared.signedIn;
  bool _wasSignedIn = Cloud.shared.signedIn;

  @override
  void initState() {
    super.initState();
    Cloud.shared.addListener(_signedInChanged);
    _load();
  }

  Future<void> _signedInChanged() async {
    final on = Cloud.shared.signedIn;
    if (on == _wasSignedIn) return;
    _wasSignedIn = on;
    if (on && rules != null) {
      await _syncNow(adoptRun: true);
      if (run == null && !lessonDone && progress == 0 && offer == null) {
        _newRun(0, lesson: true);
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    final raw = await DefaultAssetBundleX.rules(context);
    prefs = await SharedPreferences.getInstance();
    // 進頁面先連一次伺服器：連不上就蓋上遮罩讓使用者重試或選離線，在那之前不顯示進度
    if (!await _serverReachable()) {
      if (mounted) setState(() => _serverDown = true);
      return;
    }
    _serverDown = false;
    await WWUpdate.loadLocal();
    rules = WWBalance.pack?.rules ?? WWRules(jsonDecode(raw));
    offer = await WWUpdate.check();
    progress = prefs!.getInt('wordwar.progress') ?? 0;
    lessonDone = prefs!.getBool('wordwar.lessonDone') ?? false;
    seen = (prefs!.getStringList('wordwar.seenTips') ?? []).toSet();
    tier = WWStage.at(progress.clamp(0, WWStage.all.length - 1)).tier;
    final s = prefs!.getString(offline ? 'wordwar.practice' : 'wordwar.run');
    if (s != null) {
      try {
        run = WordWarRun.fromJson(jsonDecode(s))..purgeUnknown();
      } catch (_) {}
    }
    await _syncNow(adoptRun: true);
    if (!needsLogin &&
        run == null &&
        !lessonDone &&
        progress == 0 &&
        offer == null) {
      _newRun(0, lesson: true);
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    Cloud.shared.removeListener(_signedInChanged);
    super.dispose();
  }

  Timer? _syncTimer;
  Future<void>? _flush; // 放棄或結束時馬上送出的同步，開下一局前要等它
  /// 打完一步 5 秒後同步到帳號（連續操作只送最後一次）
  void _scheduleSync() {
    _syncTimer?.cancel();
    // 放棄或結束馬上送，下一次開局才不會接回舊局
    if (run == null) {
      _flush = _syncNow(adoptRun: false);
      return;
    }
    _syncTimer = Timer(
      const Duration(seconds: 5),
      () => _syncNow(adoptRun: false),
    );
  }

  String _seasonKey() {
    final t = DateTime.now().toUtc().add(const Duration(hours: 8));
    return '${t.year}-T${(t.month - 1) ~/ 4 + 1}';
  }

  /// adoptRun：剛開頁面時，帳號上比較新的局直接接過來（iOS、安卓通用）
  Future<void> _syncNow({required bool adoptRun}) async {
    if (offline || run?.practice == true || run?.lesson == true) return;
    final r = await WWSync.sync(
      season: _seasonKey(),
      progress: progress,
      run: run,
    );
    if (r == null) return;
    if (r.season == _seasonKey() && r.progress > progress) {
      progress = r.progress;
      prefs?.setInt('wordwar.progress', progress);
    }
    await WWSync.saveDex(r.dex);
    if (adoptRun && r.run != null && r.runAt > await WWSync.runAt()) {
      run = r.run;
      await WWSync.setRunAt(r.runAt);
      prefs?.setString('wordwar.run', jsonEncode(run!.toJson()));
    }
    if (mounted) setState(() {});
  }

  void _save() {
    WWSync.touch();
    _scheduleSync();
    final key = offline ? 'wordwar.practice' : 'wordwar.run'; // 離線練習的局另存，不碰連線的局
    if (run == null) {
      prefs?.remove(key);
    } else {
      prefs?.setString(key, jsonEncode(run!.toJson()));
    }
  }

  void _act(void Function(WordWarRun r) f) {
    setState(() => f(run!));
    _save();
  }

  /// 開局：照 iOS 按下就停用開始按鈕和關卡格（starting），結束後才解開
  Future<void> _begin(int i) async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      if (!await _allowStart()) return;
      if (offline) return _newRun(i);
      await _flush;
      final r = await WWSync.open(season: _seasonKey(), run: _makeRun(i));
      if (!mounted) return;
      if (r == null) {
        unawaited(presentFull(context, const ProPaywall()));
      } else {
        _show(r);
      }
    } catch (_) {
      _alert('連不上伺服器，請重試');
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  bool _starting = false, _briefing = false;

  /// 賽季收尾（每日免費場次在 wordwar_open 扣）
  ({String name, String lastDay}) _season() {
    final t = DateTime.now().toUtc().add(const Duration(hours: 8));
    final q = (t.month - 1) ~/ 4;
    final end = DateTime.utc(
      t.year,
      q * 4 + 5,
      1,
    ).subtract(const Duration(days: 1));
    return (name: '${t.year} S${q + 1}', lastDay: '${end.month}/${end.day}');
  }

  /// 離線模式：連線的局先收起來（存檔不動），只接自己的練習局
  void _goOffline() {
    final s = prefs?.getString('wordwar.practice');
    WordWarRun? practice;
    if (s != null) {
      try {
        practice = WordWarRun.fromJson(jsonDecode(s))..purgeUnknown();
      } catch (_) {}
    }
    setState(() {
      offline = true;
      run = practice;
    });
  }

  /// 連不上伺服器：問要不要離線模式（重試會再連一次，onRetry 之後接著做原本的事）
  void _askOffline({VoidCallback? onRetry, VoidCallback? onOffline}) {
    if (!mounted) return;
    showAlert(
      context,
      '連不上伺服器',
      message: '要開始離線模式嗎？離線的局只是練習：不計通關進度、不耗每日場次、不上排行。',
      actions: [
        AlertAction('重試', onTap: onRetry),
        AlertAction(
          '開始離線模式',
          bold: true,
          onTap: () {
            _goOffline();
            onOffline?.call();
          },
        ),
      ],
    );
  }

  /// 開局、進對局前、打完一場都要連一次伺服器；離線模式不查
  Future<bool> _ensureOnline({VoidCallback? onRetry}) async {
    if (offline) return true;
    if (await _serverNow() != null) return true;
    _askOffline(onRetry: onRetry);
    return false;
  }

  Future<bool> _allowStart() async {
    if (offline) return true;
    final now = await _serverNow();
    // iOS 開局失敗只提示「連不上伺服器，請重試」，不在這裡問離線
    if (now == null) {
      _alert('連不上伺服器，請重試');
      return false;
    }
    final t = now.toUtc().add(const Duration(hours: 8));
    final q = (t.month - 1) ~/ 4;
    final end = DateTime.utc(t.year, q * 4 + 5, 1);
    if (end.difference(t).inMinutes < 30) {
      _alert('本季即將結算，00:00 後再開新局');
      return false;
    }
    final key = '${t.year}-T${q + 1}';
    final old = prefs?.getString('wordwar.season');
    WWStage.season = key;
    if (old != null && old != key) {
      WWStage.season = old; // 用上一季的大階算目前在哪一階
      final tier = WWStage.at(progress).tier;
      WWStage.season = key;
      final to = (tier - 3).clamp(1, 6);
      final f = WWStage.all.indexWhere((e) => e.tier == to);
      progress = f < 0 ? 0 : f;
      prefs?.setInt('wordwar.progress', progress);
      run = null;
      prefs?.remove('wordwar.run');
      if (mounted) setState(() {});
    }
    prefs?.setString('wordwar.season', key);
    return true;
  }

  Future<bool> _serverReachable() async =>
      offline || await _serverNow() != null;

  Future<DateTime?> _serverNow() async {
    try {
      final c = HttpClient()..connectionTimeout = const Duration(seconds: 6);
      final rq = await c.headUrl(Uri.parse('${CloudConfig.url}/rest/v1/'));
      rq.headers.set('apikey', CloudConfig.key);
      final rs = await rq.close();
      final d = rs.headers.value('date');
      c.close();
      return d == null ? null : HttpDate.parse(d);
    } catch (_) {
      return null;
    }
  }

  /// 開局被擋：iOS 的「沒辦法開始」提示框（標題固定，內容是原因）
  void _alert(String m) => showAlert(context, '沒辦法開始', message: m);

  void _newRun(int i, {bool lesson = false}) =>
      _show(_makeRun(i, lesson: lesson));

  void _show(WordWarRun r) {
    chosen = null;
    _briefing = r.lesson != true && r.node == 0 && (r.affixes ?? []).isNotEmpty;
    setState(() => run = r);
    _save();
  }

  WordWarRun _makeRun(int i, {bool lesson = false}) {
    final stage = WWStage.at(i);
    final words = <WWWord>[
      for (final lv in const ['1', '2', '3', '4', '5', '6'])
        for (final e in Dict.entriesOfLevel(lv))
          if (!e.w.contains(' ') && e.zh.isNotEmpty)
            WWWord(e.w, e.pos, int.parse(lv)),
    ];
    final r = WordWarRun(
      rules!,
      stage.difficulty,
      words,
      DateTime.now().microsecondsSinceEpoch,
    );
    r.setUp(i);
    if (!lesson && prefs?.getBool('wordwar.review') == true) {
      _reviewFirst(r, words);
    }
    if (offline && !lesson) r.practice = true;
    if (lesson) {
      r.lesson = true;
      r.affixes = null;
      r.gold = r.gold > 20 ? r.gold : 20;
    }
    return r;
  }

  void _reviewFirst(WordWarRun r, List<WWWord> words) {
    final due = AppStore.shared.words
        .where((w) => w.isDue)
        .map((w) => w.term)
        .toSet();
    WWRecord.all().then((d) {
      final bad = d.entries.where((e) => e.value.wrong > 0).map((e) => e.key);
      final set = {...due, ...bad};
      final first = words.where((w) => set.contains(w.term)).toList();
      if (first.isEmpty || !mounted) return;
      r.prefer(first, words, rl);
      setState(() {});
      _save();
    });
  }

  void _quit() {
    if (run?.lesson == true) {
      lessonDone = true;
      prefs?.setBool('wordwar.lessonDone', true);
    }
    setState(() => run = null);
    prefs?.remove(offline ? 'wordwar.practice' : 'wordwar.run');
  }

  // ───── 還沒做的選擇（開局策略、投資策略、補給、遭遇事件）整頁蓋住對局 ─────
  String? _pending(WordWarRun x) {
    if (x.cleared != null) return null;
    if (x.picksLeft > 0) return 'pick-${x.picksLeft}';
    if (x.tacticOffer != null) return 'tactic-${x.node}';
    if (x.supplyOffer != null) return 'supply-${x.node}';
    if (rl.nodes[x.node] == 'encounter' && x.visited != x.node) {
      return 'event-${x.node}';
    }
    return null;
  }

  String _phase(WordWarRun x) => x.tacticOffer != null
      ? 'tactic'
      : x.supplyOffer != null
      ? 'supply'
      : '';

  String _nodeTitle(WordWarRun x, {String phase = ''}) {
    final kind =
        const {'tactic': '投資策略', 'supply': '補給'}[phase] ??
        {
          'reward': '獎勵關',
          'battle': const [4, 8, 12].contains(x.node) ? '頭目' : '戰鬥',
          'encounter': '遭遇事件',
        }[rl.nodes[x.node]] ??
        '';
    final stage = x.stage == null ? '' : '${WWStage.at(x.stage!).title}・';
    return '$stage${wwNodeLabel(x.node, supply: phase.isNotEmpty)} 節點・$kind';
  }

  String? get _splashKey {
    final x = run;
    if (x == null || x.cleared != null || offer != null) return null;
    return '${x.stage ?? -1}-${x.node}-${_phase(x)}';
  }

  Future<void> _announce(WordWarRun x) async {
    announcing = true;
    setState(() => banner = _nodeTitle(x, phase: _phase(x)));
    await Future.delayed(const Duration(milliseconds: 1800));
    if (!mounted) return;
    setState(() => banner = null);
    await Future.delayed(const Duration(milliseconds: 500));
    announcing = false;
    // 開局詞條：節點過場結束後跳一次
    if (_briefing && mounted && run != null) {
      _briefing = false;
      final r = run!;
      showAlert(
        context,
        '開局詞條',
        message: [
          for (final a in r.affixes ?? <String>[])
            a == 'picky' && r.resist != null
                ? '${wwAffixTitle(a)}（${_posName[r.resist]}詞）'
                : wwAffixTitle(a),
        ].join('\n'),
        actions: [const AlertAction('開始', bold: true)],
      );
    }
  }

  void _markSeen(String id) {
    seen.add(id);
    prefs?.setStringList('wordwar.seenTips', seen.toList());
  }

  // ───── 教學 ─────
  Future<void> _tips() async {
    final r = run;
    if (tipBusy ||
        r == null ||
        r.lesson != true ||
        r.cleared != null ||
        offer != null ||
        !mounted ||
        announcing ||
        banner != null) {
      return;
    }
    tipBusy = true;
    try {
      final inGame = _pending(r) == null;
      if (inGame &&
          !seen.contains('intro') &&
          kHud.currentContext != null &&
          kGo.currentContext != null) {
        _markSeen('intro');
        await showSpotlight(context, [
          WWSpotStep(
            'hud',
            '生命・金幣・商店等級',
            '生命歸零就失敗。金幣用來買角色、裝備和刷新，括號是下一關會加的利息。',
            kHud,
          ),
          WWSpotStep(
            'track',
            '節點',
            '每個位面有獎勵、戰鬥、補給、遭遇和最後的頭目，亮起來的是你現在的位置。',
            kTrack,
          ),
          WWSpotStep(
            'field',
            '場上・後台・備戰席',
            '把單字拖到格子裡：場上的出戰、後台的支援，備戰席放待命的。點一下單字看詳情。',
            kField,
          ),
          WWSpotStep('traits', '詞性羈絆', '場上同詞性的單字越多，這個詞性的加成越強。', kTraits),
          WWSpotStep('shop', '商店', '買新角色、把重複的升星，也能刷新、鎖定貨架或升級商店。', kShop),
          WWSpotStep('gear', '裝備', '買來的裝備放在背包，往上拖到角色身上；點一下看加成。', kGear),
          WWSpotStep('go', '開戰', '準備好就按開戰，打完會結算金幣和生命。', kGo),
        ]);
        return;
      }
      if (!seen.contains('intro') && inGame) return;
      final kind =
          const {
            0: 'reward',
            3: 'reward',
            7: 'reward',
            11: 'reward',
            1: 'battle',
            5: 'battle',
            9: 'battle',
            2: 'event',
            6: 'event',
            10: 'event',
            4: 'boss',
            8: 'boss',
            12: 'boss',
          }[r.node] ??
          'battle';
      final calm =
          r.supplyOffer == null && r.tacticOffer == null && r.picksLeft == 0;
      final all = <(String, String, String)>[
        (
          r.picksLeft > 0 ? 'pick' : '',
          '投資環境',
          '每個階段開始先選投資環境，它會改變整個階段的規則，例如敵人更強但獎勵更多。選好就不能換，高階要選兩個。',
        ),
        (
          r.tacticOffer != null ? 'tactic' : '',
          '投資策略',
          '遭遇節點前會三選一：有的立刻給金幣、補血，有的讓之後某場更強。',
        ),
        (
          r.supplyOffer != null ? 'supply' : '',
          '補給 3 選 1',
          '每次選一組同時拿到角色和裝備。已有的角色再拿會升星，刷新一次可以換一批。',
        ),
        (
          calm && kind == 'reward' ? 'reward' : '',
          '獎勵關',
          '要打一場，但輸了也不扣生命。打贏才拿額外金幣，打不完也沒關係。趁這時候買角色、升星、整理隊伍。',
        ),
        (
          calm && kind == 'battle' ? 'battle' : '',
          '戰鬥',
          '按開戰後自動對打，每個回合依行動條出手。打贏拿金幣，輸了扣生命。有些戰鬥分兩波。',
        ),
        (
          calm && kind == 'event' ? 'event' : '',
          '遭遇事件',
          '打倒夠多敵人就算達標，沒達標扣生命。點敵人上方的 i 看標準。這裡的敵人比一般戰鬥更強。',
        ),
        (
          calm && kind == 'boss' ? 'boss' : '',
          '頭目',
          '每個位面最後一關，血量和傷害都高，還會分擔傷害。打贏才能進下一個位面。',
        ),
      ];
      for (final t in all) {
        if (t.$1.isEmpty || seen.contains(t.$1)) continue;
        _markSeen(t.$1);
        await showAlert(
          context,
          t.$2,
          message: t.$3,
          actions: const [AlertAction('知道了', bold: true)],
        );
        break;
      }
    } finally {
      tipBusy = false;
    }
  }

  // ───── 外框 ─────
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final k = _splashKey;
      if (k != null &&
          k != announced &&
          run != null &&
          rules != null &&
          !announcing) {
        if (needsLogin) return;
        announced = k;
        _announce(run!);
      } else if (!needsLogin) {
        _tips();
      }
    });
    final r = run;
    final title = r == null ? '字庫戰爭' : '字庫戰爭';
    return Stack(
      children: [
        Positioned.fill(
          child: Scaffold(
            backgroundColor: p.bg,
            appBar: (rules != null && offer == null && (r == null || needsLogin))
                ? null
                : PreferredSize(
                    // 和 NavPage 的頁首一樣：狀態列 + 8、44 高的圓鈕，右側按鈕離邊 16
                    preferredSize: Size.fromHeight(
                      MediaQuery.paddingOf(context).top + 58,
                    ),
                    child: Container(
                      color: p.bg,
                      padding: EdgeInsets.fromLTRB(
                        16,
                        MediaQuery.paddingOf(context).top + 8,
                        16,
                        6,
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: CircleBtn(
                              icon: SFIcons.xmark,
                              size: 44,
                              label: '關閉',
                              onTap: () => Navigator.pop(context),
                            ),
                          ),
                          GestureDetector(
                            onLongPress: kDebugMode && r != null
                                ? _debugCloze
                                : null,
                            child: Text(
                              title,
                              style: ts(F.headline, w: w6, c: p.ink),
                            ),
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (r != null && rules != null && !needsLogin)
                                  BarText('放棄', onTap: _confirmQuit),
                                if (r != null && rules != null && !needsLogin)
                                  GestureDetector(
                                    onLongPress: kDebugMode
                                        ? () => _playMerge('project', 1, 2)
                                        : null,
                                    child: CircleBtn(
                                      icon: SFIcons.questionCircle,
                                      size: 44,
                                      label: '說明',
                                      onTap: _help,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
            body: Stack(
              children: [
                Positioned.fill(
                  child: rules == null
                      // iOS：沒連上前只是頁面底色，連不上才出現遮罩提示
                      ? (_serverDown ? _clockMask(p) : const SizedBox.shrink())
                      : offer != null
                      ? _gate(p)
                      : needsLogin
                      ? _loginGate(p)
                      : r == null
                      ? _start(p)
                      : _pending(r) != null
                      ? _choicePage(p, r)
                      : _game(p, r),
                ),
                if (fx != null) Positioned.fill(child: fx!),
              ],
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: Material(
              type: MaterialType.transparency,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: banner == null
                    ? const SizedBox.shrink()
                    : WWNodeSplash(key: ValueKey(banner), title: banner!),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _confirmQuit() => showAlert(
    context,
    '放棄這一局？',
    actions: [
      const AlertAction('取消'),
      AlertAction('放棄', destructive: true, bold: true, onTap: _quit),
    ],
  );

  void _help() {
    const steps = [
      ('生命・金幣・商店等級', '生命歸零就失敗。金幣用來買角色、裝備和刷新，括號是下一關會加的利息。'),
      ('節點', '每個位面有獎勵、戰鬥、補給、遭遇和最後的頭目，亮起來的是你現在的位置。'),
      ('場上・後台・備戰席', '把單字拖到格子裡：場上的出戰、後台的支援，備戰席放待命的。點一下單字看詳情。'),
      ('詞性羈絆', '場上同詞性的單字越多，這個詞性的加成越強。'),
      ('商店', '買新角色、把重複的升星，也能刷新、鎖定貨架或升級商店。'),
      ('裝備', '買來的裝備放在背包，往上拖到角色身上；點一下看加成。'),
      ('開戰', '準備好就按開戰，打完會結算金幣和生命。'),
    ];
    var i = 0;
    void show() => showAlert(
      context,
      steps[i].$1,
      message: steps[i].$2,
      // iOS 順序：下一頁在前，關閉（role: .cancel）在最後
      actions: [
        if (i < steps.length - 1)
          AlertAction(
            '下一頁（${i + 1}/${steps.length}）',
            bold: true,
            onTap: () {
              i++;
              show();
            },
          ),
        AlertAction(i < steps.length - 1 ? '關閉' : '好'),
      ],
    );
    show();
  }

  // 照 iOS：未登入也是大標題在左、紅色 × 在右上角，內容置中
  Widget _loginGate(Palette p) => LargePage(
    title: '字庫戰爭',
    actions: [
      CircleBtn(
        icon: SFIcons.xmark,
        size: 44,
        label: '關閉',
        color: p.accent,
        onTap: () => Navigator.of(context).maybePop(),
      ),
    ],
    slivers: [
      SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '登入後即可遊玩',
                style: ts(F.headline, w: w6, c: p.ink),
              ),
              const SizedBox(height: 16),
              _compactPill(p, '登入', () => pushPage(context, const AccountPage())),
            ],
          ),
        ),
      ),
    ],
  );

  /// iOS CompactPillButtonStyle：小膠囊（內距 14／8，最矮 36，副標題字級半粗）
  Widget _compactPill(Palette p, String text, VoidCallback onTap) => InkPress(
    onTap: onTap,
    label: text,
    fill: p.accent,
    radius: 100,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 36),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Text(
          text,
          style: ts(F.sub, w: w6, c: p.onAccent),
        ),
      ),
    ),
  );

  /// iOS WWClockMask：連不上伺服器時的遮罩；「開始離線模式」與「重試」
  Widget _clockMask(Palette p) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '連不上伺服器',
            style: ts(F.headline, w: w6, c: p.ink),
          ),
          const SizedBox(height: 16),
          Text(
            '要開始離線模式嗎？離線的局只是練習：不計通關進度、不耗每日場次、不上排行。',
            textAlign: TextAlign.center,
            style: ts(F.sub, c: p.sec),
          ),
          const SizedBox(height: 16),
          _compactPill(p, '開始離線模式', () {
            _goOffline();
            _load();
          }),
          const SizedBox(height: 16),
          GestureDetector(
            onTap: _load,
            child: Text(
              '重試',
              style: ts(F.headline, w: w6, c: p.accent),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _gate(Palette p) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(SFIcons.arrowDownCircleFill, size: 52, color: p.accent),
          const SizedBox(height: 16),
          Text(
            '要先下載遊戲更新',
            style: ts(F.title2, w: w7, c: p.ink),
          ),
          const SizedBox(height: 16),
          Text(
            offer!.message,
            textAlign: TextAlign.center,
            style: ts(F.sub, c: p.sec),
          ),
          const SizedBox(height: 16),
          if (loading)
            const CircularProgressIndicator()
          else
            _pill(p, failed ? '下載失敗，重試' : '下載', () async {
              setState(() => loading = true);
              final ok = await WWUpdate.download();
              if (!mounted) return;
              if (ok) {
                final raw = await DefaultAssetBundleX.rules(context);
                rules = WWBalance.pack?.rules ?? WWRules(jsonDecode(raw));
                progress = prefs!.getInt('wordwar.progress') ?? 0;
                offer = null;
              }
              setState(() {
                loading = false;
                failed = !ok;
              });
            }),
        ],
      ),
    ),
  );

  Widget _pill(
    Palette p,
    String text,
    VoidCallback? onTap, {
    bool primary = true,
    IconData? icon,
    double h = 50,
  }) => InkPress(
    onTap: onTap,
    label: text,
    fill: primary ? p.accent : p.card,
    radius: h / 2,
    child: SizedBox(
      height: h,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20, color: primary ? p.onAccent : p.ink),
                const SizedBox(width: 8),
              ],
              Text(
                text,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: primary ? p.onAccent : p.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  // ───── 開始畫面 ─────
  Widget _start(Palette p) {
    final all = WWStage.all,
        idx = progress.clamp(0, all.length - 1),
        next = all[idx];
    final tierIdx = [
      for (var i = 0; i < all.length; i++)
        if (all[i].tier == next.tier) i,
    ];
    final done = tierIdx.where((i) => i < progress).length;
    // 照 iOS：大標題靠左，紅色 × 圓鈕在右上角（不是 NavPage 的小字置中、左上深色 ×）
    return LargePage(
      title: '字庫戰爭',
      actions: [
        CircleBtn(
          icon: SFIcons.xmark,
          size: 44,
          label: '關閉',
          color: p.accent,
          onTap: () => Navigator.of(context).maybePop(),
        ),
      ],
      slivers: [
        Sec(
          header: '${_season().name} 闖關',
          footer:
              '本季到 ${_season().lastDay}，換季後退三個大階。\n${ProStore.shared.isPro ? 'GOs PRO 不限場次。' : '免費版每天 1 場，升級 Pro 不限。'}',
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // iOS：44 粗體的季內標題
                  Text(
                    progress < all.length ? next.title : '全部通過',
                    style: ts(44, w: w7, c: p.ink),
                  ),
                  const SizedBox(height: 10),
                  ClipPath(
                    clipper: ShapeBorderClipper(
                      shape: SquircleBorder(radius: 4),
                    ),
                    child: LinearProgressIndicator(
                      value: done / tierIdx.length,
                      minHeight: 4,
                      color: p.accent,
                      backgroundColor: p.fill,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'J${next.tier} 還剩 ${tierIdx.length - done} 關・已通過 $progress 關',
                    style: ts(F.cap, c: p.sec),
                  ),
                ],
              ),
            ),
            // iOS：全寬按鈕，開局中停用
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: PrimaryButton(
                label: '開始闖關',
                icon: SFIcons.boltFill,
                width: double.infinity,
                onTap: _starting ? null : () => _begin(idx),
              ),
            ),
            RowTile(
              leading: Icon(SFIcons.listNumber, size: 21, color: p.accent),
              title: '賽季排行',
              chevron: true,
              onTap: () => pushPage(context, const WWBoardPage()),
            ),
          ],
        ),
        // iOS 順序：單字圖鑑在上，個人複習牌庫（開關）在下
        Sec(
          header: '牌庫',
          children: [
            RowTile(
              leading: Icon(SFIcons.bookClosedFill, size: 21, color: p.accent),
              title: '單字圖鑑',
              chevron: true,
              onTap: () => pushPage(context, const WWDexPage()),
            ),
            RowTile(
              leading: Icon(
                SFIcons.rectangleStackFill,
                size: 21,
                color: p.accent,
              ),
              // iOS 這列的說明是 caption（不是設定列的 footnote），所以自己組標題
              titleWidget: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('個人複習牌庫', style: ts(F.body, c: p.ink)),
                  Text('待複習、答錯過的字優先', style: ts(F.cap, c: p.sec)),
                ],
              ),
              trailing: CupertinoSwitch(
                value: prefs?.getBool('wordwar.review') == true,
                activeTrackColor: p.accent,
                onChanged: (v) =>
                    setState(() => prefs?.setBool('wordwar.review', v)),
              ),
            ),
          ],
        ),
        Sec(
          header: offline ? '關卡（練習：自選難度）' : '關卡',
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 和 iOS 的 OutlinedSegmentedPicker 一樣：一條膠囊軌道，選中的段是主題色膠囊
                  SizedBox(
                    width: double.infinity,
                    child: Segmented<int>(
                      items: [
                        for (var t = 1; t <= WWStage.tiers; t++) (t, 'J$t'),
                      ],
                      value: tier,
                      onChanged: (v) => setState(() => tier = v),
                    ),
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (c, cs) {
                      final w = (cs.maxWidth - 30) / 4;
                      return Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (var i = 0; i < all.length; i++)
                            if (all[i].tier == tier)
                              Opacity(
                                opacity: offline || i <= progress ? 1 : .4,
                                child: GestureDetector(
                                  onTap:
                                      (offline || i <= progress) && !_starting
                                      ? () => _begin(i)
                                      : null,
                                  child: Container(
                                    width: w,
                                    height: 56,
                                    // iOS：無外框的色塊，圓角 18
                                    decoration: ShapeDecoration(
                                      color: Color.alphaBlend(
                                        p.accent.withValues(
                                          alpha: all[i].promotion ? .35 : .12,
                                        ),
                                        p.card,
                                      ),
                                      shape: SquircleBorder(radius: 18),
                                    ),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          all[i].promotion
                                              ? '晉升賽'
                                              : '${all[i].tier}-${all[i].floor}',
                                          style: ts(
                                            F.headline,
                                            w: w6,
                                            c: p.ink,
                                          ),
                                        ),
                                        Icon(
                                          !offline && i < progress
                                              ? SFIcons.checkmark
                                              : offline || i <= progress
                                              ? SFIcons.playFill
                                              : SFIcons.lockFill,
                                          size: 12,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ───── HUD、軌道 ─────
  Widget _hud(Palette p, WordWarRun x) => Row(
    key: kHud,
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Row(
        children: [
          const Icon(SFIcons.heartFill, color: Color(0xFFFF2D55), size: 20),
          const SizedBox(width: 4),
          Text(
            '${x.health}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
        ],
      ),
      Row(
        children: [
          Icon(SFIcons.moneyDollarCircleFill, color: p.coinGold, size: 20),
          const SizedBox(width: 4),
          Text(
            '${x.gold}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          Text(
            ' (+${rl.interest(x.gold)})',
            style: TextStyle(
              fontSize: 14,
              color: p.coinGold.withValues(alpha: .7),
            ),
          ),
        ],
      ),
      Row(
        children: [
          Icon(SFIcons.storefrontFill, color: p.accent, size: 20),
          const SizedBox(width: 4),
          Text(
            'Lv.${x.level}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    ],
  );

  Widget _track(Palette p, WordWarRun x) {
    final range = x.node < 5
        ? [for (var i = 0; i < 5; i++) i]
        : x.node < 9
        ? [for (var i = 5; i < 9; i++) i]
        : [for (var i = 9; i < 13; i++) i];
    final supplyPhase = x.tacticOffer != null || x.supplyOffer != null;
    Widget cap(IconData icon, bool live, bool past) => Expanded(
      child: Container(
        height: 24,
        margin: const EdgeInsets.symmetric(horizontal: 3),
        decoration: inkDecoration(
          p,
          fill: Color.alphaBlend(live ? p.accent : p.card, p.card),
          radius: 12,
        ),
        child: Icon(
          icon,
          size: 13,
          color: live
              ? p.onAccent
              : past
              ? p.sec
              : p.ink,
        ),
      ),
    );
    return Row(
      key: kTrack,
      children: [
        Text(
          '位面 ${x.node < 5
              ? 1
              : x.node < 9
              ? 2
              : 3}',
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
        ),
        const SizedBox(width: 3),
        for (final i in range) ...[
          if (WordWarRun.eventNodes.contains(i))
            cap(
              SFIcons.shippingboxFill,
              i == x.node && supplyPhase,
              i < x.node || (i == x.node && !supplyPhase),
            ),
          cap(
            const {
                  'reward': SFIcons.giftFill,
                  'encounter': SFIcons.question,
                }[rl.nodes[i]] ??
                (const [4, 8, 12].contains(i)
                    ? SFIcons.crownFill
                    : SFIcons.boltFill),
            i == x.node && !supplyPhase,
            i < x.node || (i == x.node && supplyPhase == false),
          ),
        ],
      ],
    );
  }

  // ───── 整頁選擇 ─────
  Widget _choicePage(Palette p, WordWarRun x) {
    final key = _pending(x) ?? '';
    final title = x.picksLeft > 0
        ? '投資環境・3 選 1'
        : x.tacticOffer != null
        ? '投資策略・3 選 1'
        : x.supplyOffer != null
        ? '補給 3 選 1'
        : '遭遇事件';
    String hint;
    final options = <({String text, bool off, VoidCallback go, Widget? art})>[];
    if (x.picksLeft > 0) {
      final all = WWStrategy.allCases.where((s) => !x.took(s)).toList();
      final start = x.pool.isEmpty
          ? 0
          : x.pool.first.term.runes.fold(0, (a, b) => a + b);
      for (var k = 0; k < 3; k++) {
        final s = all[(start + k + (x.rerolled == key ? 3 : 0)) % all.length];
        options.add((
          text: WWStrategy.title(s),
          off: false,
          go: () => _act((r) => r.choose(s, rl)),
          art: null,
        ));
      }
      hint = x.picksLeft > 1 ? '提供本局增益・還要選 ${x.picksLeft} 個' : '提供本局增益';
    } else if (x.tacticOffer != null) {
      hint = '立即加成，或指定節點的增益';
      for (final t in x.tacticOffer!) {
        options.add((
          text: WWTactic.text(t, x.node),
          off: false,
          go: () => _act((r) => r.takeTactic(t)),
          art: null,
        ));
      }
    } else if (x.supplyOffer != null) {
      hint = '同時獲得角色與裝備';
      for (final s in x.supplyOffer!) {
        final e = Dict.lookup(s.term);
        final u =
            x.unit(s.term, rl) ?? WWUnit(name: s.term, atk: 1, spd: 1, hp: 1);
        options.add((
          text:
              '${s.term}　${e?.pos ?? ''} ${e?.zh.firstOrNull ?? ''}${s.owned ? '（已有，多一張）' : ''}\n＋ ${WWItem.name(s.item)}：${WWItem.effect(s.item)}',
          off: false,
          go: () => _act((r) => r.takeSupply(s, rl)),
          art: _supplyArt(p, u, s),
        ));
      }
    } else {
      hint = '每個節點只能選一次';
      options.addAll(_encounterOptions(x));
    }
    final rerolled = x.rerolled == key;
    final ready =
        chosen != null && chosen! < options.length && !options[chosen!].off;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: Column(
        children: [
          _hud(p, x),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          Text(hint, style: TextStyle(fontSize: 12, color: p.sec)),
          const SizedBox(height: 12),
          for (var k = 0; k < options.length; k++)
            Expanded(
              child: _option(
                p,
                options[k].text,
                off: options[k].off,
                selected: chosen == k,
                art: options[k].art,
                onTap: () => setState(() => chosen = k),
              ),
            ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: _pill(
              p,
              '刷新一次',
              rerolled
                  ? null
                  : () {
                      chosen = null;
                      _act((r) {
                        r.rerolled = key;
                        if (r.picksLeft == 0 && r.tacticOffer != null) {
                          r.rerollTactic();
                        } else if (r.picksLeft == 0 && r.supplyOffer != null) {
                          r.offerSupply(rl);
                        }
                      });
                    },
              primary: false,
              icon: SFIcons.arrowClockwise,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: _pill(
              p,
              '確認',
              ready
                  ? () {
                      final k = chosen!;
                      chosen = null;
                      options[k].go();
                    }
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _option(
    Palette p,
    String text, {
    bool off = false,
    bool selected = false,
    Widget? art,
    required VoidCallback onTap,
  }) {
    final parts = text.split('：');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Opacity(
        opacity: off ? .4 : 1,
        child: GestureDetector(
          onTap: off ? null : onTap,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            alignment: Alignment.center,
            decoration: inkDecoration(
              p,
              radius: Radii.section,
              outline: selected ? p.accent : p.inkOutline,
              outlineWidth: selected ? 3 : inkLine,
            ),
            child:
                art ??
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      parts[0],
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                    if (parts.length > 1)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          parts.skip(1).join('：'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 16),
                        ),
                      ),
                  ],
                ),
          ),
        ),
      ),
    );
  }

  Widget _supplyArt(Palette p, WWUnit u, WWSupply s) => Row(
    children: [
      Expanded(
        child: Center(
          child: SizedBox(
            width: 150,
            height: 128,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(child: wwToken(p, u, 128)),
                if (s.owned)
                  Positioned(
                    right: -6,
                    top: -8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: inkDecoration(p, fill: p.accent, radius: 12),
                      child: Text(
                        '已有',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: p.onAccent,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      const Icon(SFIcons.plus, size: 18),
      Expanded(
        child: Center(
          child: Container(
            width: 150,
            height: 128,
            padding: const EdgeInsets.all(8),
            decoration: ShapeDecoration(
              shape: SquircleBorder(
                radius: Radii.section,
                side: BorderSide(color: p.ter, width: 1.0),
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _artIcon(p, 40),
                const SizedBox(height: 4),
                Text(
                  WWItem.name(s.item),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    decoration: TextDecoration.underline,
                  ),
                ),
                Text(
                  WWItem.effect(s.item),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );

  Widget _artIcon(Palette p, double size) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: p.accent.withValues(alpha: .16),
      shape: BoxShape.circle,
    ),
    child: Icon(SFIcons.sparkles, size: size * .46, color: p.accent),
  );

  List<({String text, bool off, VoidCallback go, Widget? art})>
  _encounterOptions(WordWarRun x) {
    final ev =
        ((const {2: 0, 6: 1}[x.node] ?? 2) +
            (x.rerolled == 'event-${x.node}' ? 1 : 0)) %
        3;
    final bet = WWBalance.i('betCost');
    ({String text, bool off, VoidCallback go, Widget? art}) o(
      String t,
      bool off,
      VoidCallback go,
    ) => (text: t, off: off, go: go, art: null);
    final rest = o(
      '野外休息：生命 +${WWBalance.i('restHeal')}',
      x.health >= x.maxHealth,
      () => _act((r) {
        r.health = [
          r.maxHealth,
          r.health + WWBalance.i('restHeal'),
        ].reduce((a, b) => a < b ? a : b);
        r.visited = r.node;
      }),
    );
    final scrap = o(
      '路邊拾荒：金幣 +${WWBalance.i('scrapGold')}',
      false,
      () => _act((r) {
        r.gold += WWBalance.i('scrapGold');
        r.visited = r.node;
      }),
    );
    Future<void> quiz(void Function(bool) done) async {
      final terms = x.pool
          .map((w) => w.term)
          .where((t) => Dict.lookup(t) != null)
          .toList();
      if (terms.isEmpty) return;
      final ok = await _spell(x.rng.pick(terms));
      done(ok);
    }

    switch (ev) {
      case 0:
        return [
          o('拼寫賭局：押 $bet 金幣，答對拿回 ${WWBalance.i('betPrize')}', x.gold < bet, () {
            _act((r) => r.gold -= bet);
            quiz((ok) => _act((r) => r.betGold(ok)));
          }),
          o('免費換卡：下次刷新免費', false, () => _act((r) => r.freeSwap())),
          o(
            '以血換錢：生命 -${WWBalance.i('bloodHealth')}，金幣 +${WWBalance.i('bloodGold')}',
            x.health <= WWBalance.i('bloodHealth'),
            () => _act((r) => r.bloodForGold()),
          ),
        ];
      case 1:
        return [
          o(
            '詞源祭壇：獻祭 ${x.sacrifice ?? '—'}，得裝備和 ${WWBalance.i('altarGold')} 金幣',
            x.recruited.length < 2,
            () => _act((r) => r.offerUp()),
          ),
          rest,
          scrap,
        ];
      default:
        return [
          o(
            '高風險對賭：答對得神話之書，答錯生命 -${WWBalance.i('gambleLoss')}',
            false,
            () => quiz((ok) => _act((r) => r.gamble(ok, rl))),
          ),
          rest,
          scrap,
        ];
    }
  }

  // ───── 對局畫面 ─────
  Widget _game(Palette p, WordWarRun x) {
    if (x.cleared != null) return _end(p, x);
    final sup = x.supplyOffer != null || x.tacticOffer != null;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
          child: _hud(p, x),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: _track(p, x),
        ),
        const SizedBox(height: 8),
        Text(
          _nodeTitle(x),
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
        ),
        for (final a in x.affixes ?? [])
          Text(
            a == 'picky'
                ? wwAffixTitle(a) +
                      (x.resist == null ? '' : '（${_posName[x.resist]}詞）')
                : wwAffixTitle(a),
            style: const TextStyle(fontSize: 11, color: Colors.orange),
          ),
        for (final pl in (x.plans ?? []).where((e) => e.node >= x.node))
          Text(
            '投資策略　${WWTactic.text(pl.tactic, pl.node - (WWTactic.target(pl.tactic, 0) ?? 0))}',
            style: TextStyle(fontSize: 11, color: p.accent),
          ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: LayoutBuilder(
              builder: (c, cs) {
                final rows = [
                  for (var z = 0; z < 3; z++) (x.capacity(z, rl) + 3) ~/ 4,
                ].fold(0, (a, b) => a + b);
                final foe = shopOpen ? 0 : 100;
                final slot = ((cs.maxHeight - 110 - foe) / rows).clamp(
                  30.0,
                  90.0,
                );
                return _field(p, x, slot, cs.maxWidth);
              },
            ),
          ),
        ),
        _shop(p, x),
        if (sup) const SizedBox(),
      ],
    );
  }

  Widget _field(Palette p, WordWarRun x, double slot, double width) {
    final team = [...x.team(rl), ...x.units(1, rl)];
    final foes = x.foes();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: SingleChildScrollView(
            key: kField,
            child: Column(
              children: [
                if (!shopOpen) _foeBlock(p, x, foes),
                Divider(color: p.sec.withValues(alpha: .3), height: 14),
                _zone(p, 0, '場上', x, slot),
                const SizedBox(height: 8),
                _zone(p, 1, '後台', x, slot),
                const SizedBox(height: 8),
                _zone(p, 2, '備戰席', x, slot),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        _traits(p, team),
      ],
    );
  }

  Widget _foeBlock(Palette p, WordWarRun x, List<WWUnit> foes) {
    if (foes.isEmpty) {
      return const SizedBox(
        height: 44,
        child: Center(
          child: Text('遭遇節點', style: TextStyle(fontWeight: FontWeight.bold)),
        ),
      );
    }
    final kind = rl.nodes[x.node];
    final reward = kind == 'reward';
    final name = reward
        ? '獎勵關'
        : kind == 'encounter'
        ? '遭遇戰'
        : const [4, 8, 12].contains(x.node)
        ? '頭目'
        : '戰鬥';
    final last = foes.map((e) => e.wave).reduce((a, b) => a > b ? a : b);
    final shown = foeWave < last ? foeWave : last;
    return Column(
      children: [
        GestureDetector(
          onTap: () => showAlert(
            context,
            name,
            message: [
              '敵人難度　${x.enemyDifficulty}',
              '基礎獲利　+${kind == 'battle' ? rl.nodeGold : WWBattle.rewardGold}',
              '基礎傷害　${reward ? '0' : '-${WWBattle.damage[kind == 'battle' ? x.node : x.node - 1] ?? 0}'}',
              if (kind == 'encounter')
                '打倒標準　${(WWBalance.v('encounterNeed') * 100).toInt()}%',
              if (kind == 'encounter') '未達標額外　-${WWBalance.i('encounterLoss')}',
            ].join('\n'),
          ),
          child: SizedBox(
            height: 32,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(SFIcons.infoCircle, size: 16),
                const SizedBox(width: 6),
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
        GestureDetector(
          onTap: () {
            if (last > 0) setState(() => foeWave = (shown + 1) % (last + 1));
          },
          child: SizedBox(
            height: 56,
            child: Row(
              children: [
                for (final f in foes.where((e) => e.wave == shown))
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: wwFoeToken(p, f),
                    ),
                  ),
                if (last > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Text(
                      '第 ${shown + 1}／${last + 1} 波',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: p.sec,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _zone(Palette p, int z, String title, WordWarRun x, double h) {
    final slots = x.capacity(z, rl);
    final spare = z == 2
        ? x.recruited.expand((t) => List.filled(x.spares(t, rl), t)).toList()
        : <String>[];
    final empty = [
      for (var s = 0; s < slots; s++)
        if (x.occupant(z, s) == null) s,
    ];
    return SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$title ${x.count(z) + spare.length}／$slots',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: p.sec,
            ),
          ),
          const SizedBox(height: 4),
          LayoutBuilder(
            builder: (c, cs) {
              final w = (cs.maxWidth - 12) / 4;
              return Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (var s = 0; s < slots; s++)
                    SizedBox(
                      width: w,
                      height: h,
                      child: _slot(p, x, z, s, h, spare, empty),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _slot(
    Palette p,
    WordWarRun x,
    int z,
    int s,
    double h,
    List<String> spare,
    List<int> empty,
  ) {
    final name = x.occupant(z, s);
    Widget body;
    if (name != null && x.unit(name, rl) != null) {
      final u = x.unit(name, rl)!;
      body = LongPressDraggable<_Drag>(
        data: _Drag.unit(name),
        delay: const Duration(milliseconds: 120),
        feedback: Material(
          color: Colors.transparent,
          child: SizedBox(width: 80, height: h, child: wwToken(p, u, h)),
        ),
        childWhenDragging: Opacity(opacity: .3, child: wwToken(p, u, h)),
        child: GestureDetector(
          onTap: () => _unitMenu(u, x),
          child: wwToken(p, u, h),
        ),
      );
    } else if (empty.contains(s) &&
        empty.indexOf(s) < spare.length &&
        x.word(spare[empty.indexOf(s)]) != null) {
      final t = spare[empty.indexOf(s)];
      body = Opacity(
        opacity: .45,
        child: GestureDetector(
          onTap: () => showAlert(
            context,
            '$t 重複卡　${Dict.lookup(t)?.zh.firstOrNull ?? ''}',
            message: '張數 ${x.copies[t] ?? 0}',
            actions: [
              const AlertAction('取消'),
              AlertAction(
                '賣出這張　+${x.sparePrice(t, rl)} 金幣',
                destructive: true,
                onTap: () => _act((r) => r.sellSpare(t, rl)),
              ),
            ],
          ),
          child: wwToken(p, WWUnit.word(x.word(t)!, 1), h),
        ),
      );
    } else {
      body = Container(
        decoration: ShapeDecoration(
          shape: SquircleBorder(
            radius: Radii.section,
            side: BorderSide(color: p.sec.withValues(alpha: .3), width: 1.0),
          ),
        ),
        alignment: Alignment.center,
        child: Text('${s + 1}', style: TextStyle(fontSize: 11, color: p.ter)),
      );
    }
    return DragTarget<_Drag>(
      onWillAcceptWithDetails: (d) {
        final g = d.data;
        if (g.unit != null) return x.canPlace(g.unit!, z, s);
        return name != null && x.gear(name).length < x.slots(name, rl);
      },
      onAcceptWithDetails: (d) {
        final g = d.data;
        if (g.unit != null) {
          _act((r) => r.place(g.unit!, z, s, rl));
        } else if (name != null) {
          _act((r) => r.equip(g.gear!, name, rl));
        }
      },
      builder: (c, cand, _) => Container(
        decoration: cand.isNotEmpty
            ? ShapeDecoration(
                shape: SquircleBorder(
                  radius: Radii.section,
                  side: BorderSide(color: p.ink, width: 3),
                ),
              )
            : null,
        child: body,
      ),
    );
  }

  void _unitMenu(WWUnit u, WordWarRun x) {
    final late =
        x.stage != null && WWStage.at(x.stage!).tier >= WWBalance.i('lateTier');
    final p = Palette.of(context);
    Widget f(String a, String b) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(a, style: TextStyle(color: p.sec)),
          const Spacer(),
          Text(b),
        ],
      ),
    );
    presentSheet(
      context,
      (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${u.name} ${'★' * u.star}　${Dict.lookup(u.name)?.zh.firstOrNull ?? ''}',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              f('攻擊', '${u.atk.toInt()}'),
              f('速度', '${u.spd.toInt()}'),
              f('生命', '${u.hp.toInt()}'),
              f('羈絆', _posName[u.pos]!),
              f('目標', u.pos == 'a' ? '群攻' : '單體'),
              f('站位', wwPostName(wwPost(u.name))),
              f(
                '裝備',
                x.gear(u.name).isEmpty
                    ? '無'
                    : x.gear(u.name).map(WWItem.name).join('、'),
              ),
              for (final g in x.gear(u.name))
                Text(
                  '${WWItem.name(g)}：${WWItem.effect(g)}',
                  style: TextStyle(fontSize: 12, color: p.sec),
                ),
              if (x.gear(u.name).isNotEmpty)
                late
                    ? Text('J5 起裝備綁定角色', style: TextStyle(color: p.sec))
                    : PillButton(
                        label: '卸下裝備（全部）',
                        height: 44,
                        width: double.infinity,
                        onTap: () {
                          Navigator.pop(c);
                          _act((r) => r.unequip(u.name));
                        },
                      ),
              const SizedBox(height: 8),
              PillButton(
                label: '賣出　+${x.sellPrice(u.name, rl)} 金幣',
                height: 44,
                width: double.infinity,
                fg: p.destructive,
                onTap: () {
                  Navigator.pop(c);
                  _act((r) => r.sell(u.name, rl));
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _traits(Palette p, List<WWUnit> team) => Column(
    key: kTraits,
    children: [
      for (final pos in const ['v', 'n', 'a', 'd'])
        Builder(
          builder: (c) {
            final n = team.where((u) => u.counts(pos)).length;
            return GestureDetector(
              onTap: () => showAlert(
                context,
                '${_posName[pos]}詞羈絆　目前 $n 人',
                message: [
                  for (final (k, t) in wwEffects(pos).indexed)
                    '${(n ~/ 2).clamp(0, 3) == k + 1 ? '▶ ' : ''}${(k + 1) * 2} 人：$t',
                ].join('\n'),
              ),
              child: Container(
                width: 36,
                height: 52,
                margin: const EdgeInsets.only(bottom: 8),
                decoration: inkDecoration(
                  p,
                  fill: Color.alphaBlend(
                    wwPosColor(p, pos).withValues(alpha: n >= 2 ? .55 : .12),
                    p.card,
                  ),
                  radius: Radii.section,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      _posName[pos]!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      n >= 2 ? 'Lv.${(n ~/ 2).clamp(0, 3)}' : '—',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      n >= 6 ? '$n' : '$n/${(n ~/ 2 + 1) * 2}',
                      style: const TextStyle(fontSize: 10),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
    ],
  );

  // ───── 商店 ─────
  Widget _shop(Palette p, WordWarRun x) {
    final empty = x.count(0) == 0;
    Widget tool(IconData icon, String text, bool off, VoidCallback f) =>
        Expanded(
          child: Opacity(
            opacity: off ? .4 : 1,
            child: GestureDetector(
              onTap: off ? null : f,
              child: Container(
                height: 44,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: inkDecoration(
                  p,
                  fill: Color.alphaBlend(p.ink.withValues(alpha: .09), p.card),
                  radius: 22,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 18, color: p.accent),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        text,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: p.accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
    return Container(
      key: kShop,
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
      decoration: inkDecoration(p, radius: 30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: () => setState(() => shopOpen = !shopOpen),
            child: SizedBox(
              height: 32,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    shopOpen ? SFIcons.chevronDown : SFIcons.chevronUp,
                    size: 18,
                  ),
                  const SizedBox(width: 4),
                  const Text(
                    '商店',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),
          if (shopOpen) ...[
            Row(
              children: [
                for (var i = 0; i < rl.slots; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: i < x.shelf.length && x.shelf[i].sold != true
                          ? _offerCard(p, x, x.shelf[i])
                          : Container(
                              height: 84,
                              decoration: inkDecoration(
                                p,
                                fill: Color.alphaBlend(p.fill, p.card),
                                radius: Radii.section,
                              ),
                            ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                tool(
                  SFIcons.arrowClockwise,
                  x.freeRefresh ? '免費' : '${x.refreshPrice(rl)}',
                  x.locked || x.gold < x.refreshPrice(rl),
                  () => _act((r) => r.refresh(rl)),
                ),
                tool(
                  x.locked ? SFIcons.lockFill : SFIcons.lockOpenFill,
                  x.locked ? '已鎖' : '鎖定',
                  false,
                  () => _act((r) => r.locked = !r.locked),
                ),
                tool(
                  SFIcons.arrowUpRightCircleFill,
                  x.upgradeCost(rl) == null
                      ? '滿級'
                      : '${x.xp ?? 0}/${x.xpNeed(rl) ?? 0} \$${x.upgradeCost(rl)}',
                  x.upgradeCost(rl) == null || x.gold < x.upgradeCost(rl)!,
                  () => _act((r) => r.upgrade(rl)),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          SizedBox(key: kGear, height: 46, child: _gearRow(p, x)),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: _pill(
              p,
              empty ? '場上要有角色才能前進' : '開戰',
              empty ? null : _go,
              h: 40,
            ),
          ),
          SizedBox(key: kGo, height: 0),
        ],
      ),
    );
  }

  Widget _offerCard(Palette p, WordWarRun x, WWOffer o) {
    final price = rl.price(o.cost);
    final blocked = x.gold < price || (x.needsRoom(o, rl) && !x.hasRoom(rl));
    final w = x.word(o.term);
    final pos = w == null ? '' : WWUnit.word(w, 1).pos;
    return Opacity(
      opacity: blocked ? .4 : 1,
      child: GestureDetector(
        onTap: blocked
            ? null
            : () {
                if (x.buy(o, rl)) {
                  setState(() {});
                  _save();
                  _ask(o);
                }
              },
        child: Container(
          height: 84,
          decoration: ShapeDecoration(
            color: wwCost(p, o.cost),
            shape: SquircleBorder(
              radius: Radii.section,
              side: BorderSide(color: wwEdge(p), width: 1.2),
            ),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    o.isNew
                        ? SFIcons.personBadgeQuestion
                        : SFIcons.arrowUpRightCircleFill,
                    size: 22,
                  ),
                  Text(
                    o.isNew ? '新角色' : '升星',
                    style: const TextStyle(fontSize: 11),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        SFIcons.moneyDollarCircleFill,
                        size: 13,
                        color: Colors.orange,
                      ),
                      Text(
                        '$price',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.orange,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Positioned(left: 7, child: wwBadge(p, pos)),
              Positioned(right: 9, child: wwDots(p, wwPost(o.term))),
            ],
          ),
        ),
      ),
    );
  }

  Widget _gearRow(Palette p, WordWarRun x) {
    Widget chip(IconData icon, String text, {bool dashed = false}) => Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: inkDecoration(
        p,
        fill: Color.alphaBlend(p.ink.withValues(alpha: .09), p.card),
        radius: 18,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: p.accent),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: p.accent,
            ),
          ),
        ],
      ),
    );
    final i = x.shopItem;
    return ListView(
      scrollDirection: Axis.horizontal,
      children: [
        Opacity(
          opacity: i == null ? .4 : 1,
          child: GestureDetector(
            onTap: () => showAlert(
              context,
              i == null ? '這次已經買過了' : WWItem.name(i),
              message: i == null
                  ? null
                  : (x.gold >= WWItem.price(i)
                        ? WWItem.effect(i)
                        : '${WWItem.effect(i)}\n\n金幣不足，要 \$${WWItem.price(i)}'),
              actions: [
                if (i != null && x.gold >= WWItem.price(i)) ...[
                  const AlertAction('取消'),
                  AlertAction(
                    '購買　\$${WWItem.price(i)}',
                    bold: true,
                    onTap: () => _act((r) => r.buyItem(rl)),
                  ),
                ] else
                  const AlertAction('好', bold: true),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Center(child: chip(SFIcons.bagFill, '購買裝備')),
            ),
          ),
        ),
        Container(
          width: 1,
          height: 24,
          margin: const EdgeInsets.only(right: 6, top: 11, bottom: 11),
          color: p.separator,
        ),
        for (final (k, item) in x.bag.indexed)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Center(
              child: LongPressDraggable<_Drag>(
                data: _Drag.gear(item, k),
                delay: const Duration(milliseconds: 120),
                feedback: Material(
                  color: Colors.transparent,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: inkDecoration(p, fill: p.accent, radius: 20),
                    child: Text(
                      WWItem.name(item),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: p.onAccent,
                      ),
                    ),
                  ),
                ),
                childWhenDragging: Opacity(
                  opacity: .3,
                  child: chip(SFIcons.backpackFill, WWItem.name(item)),
                ),
                child: GestureDetector(
                  onTap: () => showAlert(
                    context,
                    WWItem.name(item),
                    message: WWItem.effect(item),
                  ),
                  child: chip(SFIcons.backpackFill, WWItem.name(item)),
                ),
              ),
            ),
          ),
        for (var k = 0; k < (3 - x.bag.length).clamp(0, 3); k++)
          Container(
            width: 76,
            height: 36,
            margin: const EdgeInsets.only(right: 6, top: 5, bottom: 5),
            decoration: ShapeDecoration(
              shape: SquircleBorder(
                radius: 18,
                side: BorderSide(
                  color: p.sec.withValues(alpha: .3),
                  width: 1.0,
                ),
              ),
            ),
          ),
      ],
    );
  }

  // ───── 答題 ─────
  Widget? fx;
  void _playMerge(String term, int from, int to) {
    setState(
      () => fx = WWMergeFx(
        key: UniqueKey(),
        term: term,
        from: from,
        to: to,
        onDone: () {
          if (mounted) setState(() => fx = null);
        },
      ),
    );
  }

  Future<void> _ask(WWOffer o) async {
    final r = run!;
    final before = r.stars(r.copies[o.term] ?? 0, rl);
    final e = Dict.lookup(o.term);
    if (e == null) {
      _act((r) => r.answer(o, true, rl));
      return;
    }
    final cloze =
        e.ex.split(' ').length >= 8 &&
        Word.fromEntry(e, meanings: e.zh).clozeSentence != null;
    final types = const [
      [0, 1],
      [1, 2, 0],
      [2, 3],
      [3, 2],
    ][o.difficulty].where((t) => cloze || t != 2).toList();
    final t = r.pickType(o.term, types);
    final asked = DateTime.now();
    final ok = await _quizTerm(o.term, t, strict: o.difficulty == 3);
    final quick =
        DateTime.now().difference(asked).inMilliseconds / 1000 <=
        WWBalance.v('bountySeconds');
    _act((r) {
      r.answer(o, ok, rl);
      if (ok && quick && r.took('bounty')) {
        r.gold += (rl.price(o.cost) * WWBalance.v('bountyRefund')).toInt();
      }
    });
    if (ok) {
      final st = r.stars(r.copies[o.term] ?? 0, rl);
      WWRecord.update(o.term, (x) {
        if (st > x.star) x.star = st;
      });
      if (before > 0 && st > before) _playMerge(o.term, before, st);
    }
  }

  /// 除錯用：長按標題，強制出一題挖空（只在 debug 版）
  Future<void> _debugCloze() async {
    final e = Dict.all.firstWhere(
      (e) =>
          e.ex.split(' ').length >= 8 &&
          Word.fromEntry(e, meanings: e.zh).clozeSentence != null,
    );
    run!.askLog = {
      ...?run!.askLog,
      e.w: [2, 2],
    };
    await _quizTerm(e.w, 2);
  }

  Future<bool> _spell(String term) => _quizTerm(term, 3);

  /// 0 看英選中、1 看中選英、2 挖空、3 拼字
  Future<bool> _quizTerm(String term, int t, {bool strict = false}) async {
    final e = Dict.lookup(term);
    if (e == null) return true;
    final r = run!;
    final w = Word.fromEntry(e, meanings: e.zh);
    final n = (r.askLog?[term] ?? []).where((x) => x == 2).length - 1;
    if (t == 2 && n > 0) {
      final list = [
        (w.example, w.exampleZh),
        if (e.ex2.isNotEmpty) (e.ex2, e.ex2Zh),
      ];
      final pick = list[n % list.length];
      w.example = pick.$1;
      w.exampleZh = pick.$2;
    }
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Palette.of(context).bg,
      // 和其他 sheet 一樣：頂部超圓角
      shape: const SquircleBorder(radius: Radii.section, topOnly: true),
      clipBehavior: Clip.antiAlias,
      isDismissible: false,
      enableDrag: false,
      builder: (c) => SizedBox(
        height: MediaQuery.of(c).size.height * .92,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: t == 3
              ? SpellingQuestion(
                  word: w,
                  listen: false,
                  maxMeanings: 2,
                  quietWhenRight: true,
                  hideUndo: true,
                  canUndo: false,
                  onUndo: () {},
                  onGrade: (g) => Navigator.pop(
                    c,
                    strict ? g == Grade.good : g != Grade.again,
                  ),
                )
              : ChoiceQuestion(
                  word: w,
                  type: const [QType.enToZh, QType.zhToEn, QType.cloze][t],
                  team: r.recruited,
                  maxMeanings: 2,
                  quietWhenRight: true,
                  hideUndo: true,
                  canUndo: false,
                  onUndo: () {},
                  onGrade: (g) => Navigator.pop(c, g == Grade.good),
                ),
        ),
      ),
    );
    final res = ok ?? false;
    WWRecord.update(term, (x) => res ? x.right++ : x.wrong++);
    if (!res) WWRecord.mistake(term);
    return res;
  }

  // ───── 出發：戰鬥與結算 ─────
  Future<void> _go() async {
    if (!await _ensureOnline(onRetry: _go)) return;
    final r = run!;
    final tm = r.team(rl), fo = r.foes(), sp = r.units(1, rl);
    final shape = [tm.length, fo.length];
    WWResult? res;
    for (final u in tm) {
      WWRecord.update(u.name, (x) => x.gear.addAll(r.gear(u.name)));
    }
    setState(() => res = r.advance(rl));
    _save();
    if (r.cleared == true && r.lesson != true && r.practice != true) {
      final g = WWStage.grade(r.health, true);
      final next = WWStage.unlockedAfter(r.stage ?? 0, g.$2);
      if (next > progress) {
        progress = next;
        prefs?.setInt('wordwar.progress', progress);
      }
    }
    if (res == null || !mounted) return;
    final out = res!;
    if (r.cleared == true) HapticFeedback.mediumImpact();
    await Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (c) => WWReplayPage(
          result: out,
          units: [...tm, ...fo, ...sp],
          teamCount: shape[0],
          foeCount: shape[1],
          title: _nodeTitle(r),
          info: WWReplayInfo(
            health: r.health,
            gold: r.gold,
            level: r.level,
            affixes: [for (final a in r.affixes ?? <String>[]) wwAffixTitle(a)],
            strategies: [
              for (final s in r.strategies ?? <String>[]) WWStrategy.title(s),
            ],
            gear: {
              for (final u in tm)
                u.name: [for (final g in r.gear(u.name)) WWItem.name(g)],
            },
          ),
        ),
      ),
    );
    if (mounted) setState(() {});
    await _ensureOnline(); // 打完一場再連一次：連不上就問要不要離線
  }

  Widget _rankUp(Palette p, String from, String to, int steps, bool tierUp) =>
      Semantics(
        label: '$from 晉升到 $to，$steps 段',
        excludeSemantics: true,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 900),
          curve: Curves.elasticOut,
          builder: (_, v, _) {
            final o = v.clamp(0.0, 1.0);
            return Opacity(
              opacity: o,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (tierUp)
                    Transform.rotate(
                      angle: -.52 * (1 - v),
                      child: Transform.scale(
                        scale: .2 + .8 * v,
                        child: Icon(
                          SFIcons.crownFill,
                          size: 46,
                          color: p.unsureYellow,
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        from,
                        style: ts(F.title, w: w7, c: p.sec),
                      ),
                      Padding(
                        padding: EdgeInsets.only(
                          left: 14 - 12 * (1 - o),
                          right: 14,
                        ),
                        child: Icon(SFIcons.chevronRight2, color: p.accent),
                      ),
                      Transform.scale(
                        scale: .4 + .6 * v,
                        child: Text(
                          to,
                          style: ts(F.title, w: w7, c: p.accent),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Transform.scale(
                    scale: .6 + .4 * v,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: inkDecoration(p, fill: p.accent, radius: 99),
                      child: Text(
                        tierUp ? '晉升 +$steps 段' : '+$steps 段',
                        style: ts(F.headline, w: w7, c: p.onAccent),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      );

  Widget _end(Palette p, WordWarRun x) {
    final cleared = x.cleared == true;
    final g = WWStage.grade(x.health, cleared);
    final col = cleared ? p.accent : Colors.red;
    String? line, rankFrom, rankTo;
    var rankSteps = 0, tierUp = false;
    if (cleared && x.lesson != true && x.practice != true && x.stage != null) {
      final all = WWStage.all, next = WWStage.unlockedAfter(x.stage!, g.$2);
      if (next > x.stage! && next < all.length) {
        rankFrom = WWStage.at(x.stage!).title;
        rankTo = all[next].title;
        rankSteps = next - x.stage!;
        tierUp = WWStage.at(x.stage!).tier != all[next].tier;
      }
      line = next > x.stage! && next < all.length
          ? '${WWStage.at(x.stage!).title} → ${all[next].title}　+${next - x.stage!} 段'
          : next < all.length
          ? '留在 ${all[next].title}'
          : '全部通過';
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Column(
        children: [
          const Spacer(),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
            decoration: inkDecoration(p, radius: Radii.section),
            child: Column(
              children: [
                Text(
                  x.lesson == true
                      ? '教學完成'
                      : x.practice == true
                      ? (cleared ? '練習完成' : '練習失敗')
                      : cleared
                      ? '通關！'
                      : '挑戰失敗',
                  style: TextStyle(
                    fontSize: 40,
                    fontWeight: FontWeight.bold,
                    color: col,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  '評級 ${g.$1}',
                  style: TextStyle(
                    fontSize: 56,
                    fontWeight: FontWeight.bold,
                    color: col,
                  ),
                ),
                if (line != null && rankFrom != null) ...[
                  const SizedBox(height: 24),
                  _rankUp(p, rankFrom, rankTo!, rankSteps, tierUp),
                ] else if (line != null) ...[
                  const SizedBox(height: 24),
                  Text(
                    line,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: p.accent,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Spacer(),
          SizedBox(
            width: double.infinity,
            child: _pill(p, '回開始畫面', () {
              if (x.lesson == true) {
                lessonDone = true;
                prefs?.setBool('wordwar.lessonDone', true);
              }
              setState(() => run = null);
              prefs?.remove(offline ? 'wordwar.practice' : 'wordwar.run');
            }),
          ),
        ],
      ),
    );
  }
}

class DefaultAssetBundleX {
  static Future<String> rules(BuildContext c) =>
      DefaultAssetBundle.of(c).loadString('assets/wordwar_rules.json');
}
