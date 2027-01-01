// 單字對戰：十題即時對戰，有段位和賽季。答案、時間和分數都由 supabase/05_對戰基礎.sql 決定，App 只顯示狀態和送出點選。
// 排版照 iOS 版 Battle.swift。

import 'ink.dart';
import 'local_battle.dart';

import 'dart:async';
import 'dart:io' show Platform, Process;
import 'dart:math' as math;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart' show HapticFeedback;

import 'services.dart' show Feedback2;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';

import 'account_page.dart';
import 'battle_rules.dart';
import 'battle_season.dart';
import 'clock.dart';
import 'cloud.dart';
import 'dictionary.dart';
import 'exam.dart' show AnswerOption, AnswerState;
import 'friends.dart';
import 'models.dart';
import 'onboarding.dart';
import 'pro.dart' show isDevApp;
import 'settings.dart';
import 'store.dart';
import 'study_flow.dart';
import 'theme.dart';
import 'widgets.dart';
import 'squircle.dart';
import 'sf_icons.dart';
import 'sheets.dart';

class BattleSide {
  BattleSide(Map<String, dynamic> j)
    : name = j['name'] as String,
      pid = j['pid'] as String?,
      rating = j['rating'] as int,
      tier = j['tier'] as int,
      tierName = j['tier_name'] as String?,
      score = j['score'] as int? ?? 0;
  final String name;
  final String? pid, tierName;
  final int rating, tier, score;

  /// 段位名稱（尊貴鉑金…傳奇卷神），舊資料沒有就顯示等級
  String get tierText => tierName ?? levelLabel('$tier');
}

class BattlePlayer extends BattleSide {
  BattlePlayer(super.j)
    : wins = j['wins'] as int,
      losses = j['losses'] as int,
      draws = j['draws'] as int,
      tierFrom = j['tier_from'] as int?,
      tierNext = j['tier_next'] as int?,
      nextName = j['next_name'] as String?,
      season = j['season'] as String?,
      seasonNotice = j['season_notice'] as String?,
      open = j['open'] as bool? ?? true,
      freeLeft = j['free_left'] as int?,
      hidden = j['hidden'] as bool? ?? false,
      retest = j['retest'] as bool? ?? false,
      rankedLock = j['ranked_lock'] as String?,
      rankedLockedAt = j['ranked_locked_at'] as String?,
      raw = j;
  final int wins, losses, draws;
  final int? tierFrom, tierNext;
  final String? nextName, season, seasonNotice;
  final bool open, hidden;

  /// 開發者要這個人重新做 18 題程度測驗（battle_players.retest）
  final bool retest;

  /// 排位賽被暫停的原因；沒被暫停是 null。rankedLockedAt 用來每次暫停只跳一次提示
  final String? rankedLock, rankedLockedAt;

  /// 免費版今天還能打幾場排名賽；Pro 是 null
  final int? freeLeft;
  final Map<String, dynamic> raw;
}

class BattleQuestion {
  BattleQuestion(Map<String, dynamic> j)
    : n = j['n'] as int,
      toZh = j['to_zh'] as bool,
      prompt = j['prompt'] as String,
      options = (j['options'] as List).cast<String>(),
      pos = j['pos'] as String? ?? '';
  final int n;
  final bool toZh;
  final String prompt;
  final List<String> options;

  /// 這個字的詞性（n.、v.、adj./adv.…），沒有時是空字串
  final String pos;
}

class BattleLast {
  BattleLast(Map<String, dynamic> j)
    : n = j['n'] as int,
      answer = j['answer'] as int,
      pick = j['pick'] as int?,
      points = j['points'] as int,
      opponentPoints = j['opponent_points'] as int,
      term = j['term'] as String? ?? '',
      zh = j['zh'] as String? ?? '';
  final int n, answer, points, opponentPoints;
  final String term, zh;
  final int? pick;
}

class BattleWord {
  BattleWord(Map<String, dynamic> j)
    : term = j['term'] as String,
      zh = j['zh'] as String,
      right = j['right'] as bool;
  final String term, zh;
  final bool right;
}

class BattleOutcome {
  BattleOutcome(Map<String, dynamic> j)
    : outcome = j['outcome'] as String,
      reason = j['reason'] as String,
      delta = j['delta'] as int,
      words = [
        for (final w in j['words'] as List)
          BattleWord(w as Map<String, dynamic>),
      ],
      breakdown = [
        for (final b in (j['breakdown'] as List? ?? const []))
          ((b as Map<String, dynamic>)['label'] as String, b['value'] as int),
      ],
      tierFrom = j['tier_from'] as int?,
      tierNext = j['tier_next'] as int?,
      nextName = j['next_name'] as String?,
      rematch = j['rematch'] as String?,
      canRematch = j['can_rematch'] as bool? ?? false;
  final String outcome, reason;

  /// 朋友對戰才有：「再來一場」開了，mine 是在等朋友，theirs 是朋友在等
  final String? rematch;
  final bool canRematch;
  final int delta;
  final List<BattleWord> words;

  /// 這局加扣分的明細：基本 +20、對手較強 +2…
  final List<(String, int)> breakdown;
  final int? tierFrom, tierNext;
  final String? nextName;
}

class BattleState {
  BattleState(Map<String, dynamic> j)
    : id = j['id'] as String,
      status = j['status'] as String,
      rated = j['rated'] as bool,
      round = j['round'] as int,
      now = (j['now'] as num).toDouble(),
      you = BattleSide(j['you'] as Map<String, dynamic>),
      opponent = j['opponent'] == null
          ? null
          : BattleSide(j['opponent'] as Map<String, dynamic>),
      starts = (j['starts'] as num?)?.toDouble(),
      ends = (j['ends'] as num?)?.toDouble(),
      opponentAnswered = j['opponent_answered'] as bool? ?? false,
      question = j['question'] == null
          ? null
          : BattleQuestion(j['question'] as Map<String, dynamic>),
      last = j['last'] == null
          ? null
          : BattleLast(j['last'] as Map<String, dynamic>),
      result = j['result'] == null
          ? null
          : BattleOutcome(j['result'] as Map<String, dynamic>),
      rounds = j['rounds'] as int? ?? 10,
      roundMs = j['round_ms'] as int? ?? 10000,
      note = j['note'] as String?,
      boss = j['boss'] as String?;
  final int rounds, roundMs;

  /// 隱藏電腦的開場台詞；只有對手是它的時候才有
  final String? boss;

  /// 倒數畫面的說明，例如「你們今天已經對戰 3 場，這場不計分」
  final String? note;
  final String id, status;
  final bool rated, opponentAnswered;
  final int round;
  final double now;
  final double? starts, ends;
  final BattleSide you;
  final BattleSide? opponent;
  final BattleQuestion? question;
  final BattleLast? last;
  final BattleOutcome? result;
}

/// 自動對戰（tools/自動對戰_Android.sh）：開發版讀 debug.juango.autoplay 這個系統屬性，
/// 有秒數就一打開 App 就進單字對戰配對，每題開始後那麼多秒選正確答案，打完 5 秒後再開下一場，
/// 每一步都印到 logcat（腳本會顯示在終端機）
class BattleAutoplay {
  static double? delay;

  /// debug.juango.battle 有值（例如 boss）就不連伺服器，直接打開那個展示畫面
  static String? demoStep;

  static Future<void> read() async {
    if (!isDevApp || !Platform.isAndroid) return;
    try {
      final r = await Process.run('getprop', ['debug.juango.autoplay']);
      delay = double.tryParse('${r.stdout}'.trim());
      final d =
          '${(await Process.run('getprop', ['debug.juango.battle'])).stdout}'
              .trim();
      demoStep = d.isEmpty ? null : d;
    } catch (_) {}
  }

  static void log(String line) {
    final t = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    // ignore: avoid_print
    print(
      '[JuanGo 自動對戰 ${two(t.hour)}:${two(t.minute)}:${two(t.second)}] $line',
    );
  }

  /// 伺服器事後才說哪個是正解，所以用內建字典判斷
  static int? rightOption(BattleQuestion q) {
    List<String> meanings(String term) => Dict.lookup(term)?.zh ?? const [];
    bool matches(String zh, List<String> list) =>
        list.any((m) => m == zh || m.contains(zh) || zh.contains(m));
    final i = q.toZh
        ? q.options.indexWhere((o) => matches(o, meanings(q.prompt)))
        : q.options.indexWhere((o) => matches(q.prompt, meanings(o)));
    return i < 0 ? null : i;
  }
}

enum BattlePhase { home, searching, room, rematch, playing, finished }

class BattleModel extends ChangeNotifier {
  /// 沒做完 18 題程度測驗時 level 是 null，伺服器就不讓這個人配對
  BattleModel({
    String? level,
    bool? tested,
    this.resultDelay = const Duration(seconds: 3),
    this.pollEvery = const Duration(milliseconds: 500),
  }) : level = (tested ?? (level != null || AppSettings.shared.levelTested))
           ? int.tryParse(level ?? AppSettings.shared.level) ?? 3
           : null;

  final int? level;
  final Duration resultDelay, pollEvery;

  BattlePhase phase = BattlePhase.home;
  BattlePlayer? me;
  bool meFailed = false;
  BattleState? state;
  BattleQuestion? current, previous;
  final Map<int, int> picks = {};
  String? code, error;
  int waited = 0;

  /// 自己建立、還在等人的房間：可以加電腦、切換公開／私人
  String? roomMatch;
  bool roomPublic = false, addingBot = false;

  /// 房間等候室（supabase/09_房間等候室.sql）：自己是不是房主、房客在不在、房客準備好了沒
  bool roomHost = true, roomGuest = false, guestReady = false, roomBusy = false;

  /// 這個房間邀請過的好友：pid → sent 等待回覆、seen 已看到、declined 已拒絕、accepted 已接受
  final Map<String, String> invites = {};

  /// 剛按過邀請的時間：伺服器 5 秒內重複按不算，按鈕也先停用
  final Map<String, DateTime> _invitedAt = {};
  bool justInvited(String? pid) =>
      DateTime.now().difference(_invitedAt[pid] ?? DateTime(2000)) <
      const Duration(seconds: 5);
  bool _noInviteStatus = false;

  /// 這次配對開始的時間：等待畫面的時鐘用手機自己算，每秒都會跳，不用等伺服器
  DateTime searchStarted = DateTime.now();

  double _clockOffset = 0, _bestTrip = double.infinity;
  int _run = 0; // 每次換畫面就加一，舊的輪詢看到不同的值就停
  bool _demo = false, _closed = false, _noLobby = false;

  Cloud get _cloud => Cloud.shared;

  /// 逾時設短一點：以前一個卡住的請求會讓整場停住，直到 30 秒後才放棄
  Future<Object?> _rpc(String name, [Map<String, dynamic> args = const {}]) =>
      _cloud.rpc(name, args, const Duration(seconds: 5));
  double get _local => DateTime.now().millisecondsSinceEpoch.toDouble();
  double get serverNow => _local + _clockOffset;

  void _set(VoidCallback f) {
    f();
    if (!_closed) notifyListeners();
  }

  void _reset(BattlePhase p) {
    _run++;
    phase = p;
    state = current = previous = null;
    picks.clear();
    code = error = null;
    waited = 0;
    roomMatch = null;
    roomPublic = addingBot = false;
    roomHost = true;
    roomGuest = guestReady = roomBusy = false;
    invites.clear();
    _invitedAt.clear();
    searchStarted = DateTime.now();
    _bestTrip = double.infinity;
    if (!_closed) notifyListeners();
  }

  void _fail(int run, Object e) {
    if (run != _run) return;
    _reset(BattlePhase.home);
    _set(() => error = '$e');
  }

  Future<void> _wait(Duration d) => Future<void>.delayed(d);

  static String _clean(Object e) => '$e'.replaceFirst(RegExp(r'（\d+）$'), '');

  static const reportReasons = [
    ('vulgar', '不雅'),
    ('offensive', '冒犯'),
    ('impersonation', '冒充他人'),
    ('other', '其他'),
  ];

  /// 檢舉暱稱。成功回傳 null，失敗回傳原因
  Future<String?> report(String pid, String reason) async {
    if (_demo) return null;
    try {
      await _cloud.rpc('battle_report', {
        'p_pid': pid,
        'p_reason': reason,
      }, const Duration(seconds: 10));
      return null;
    } catch (e) {
      return _clean(e);
    }
  }

  Future<String?> block(String pid) async {
    if (_demo) return null;
    try {
      await _cloud.rpc('battle_block', {
        'p_pid': pid,
      }, const Duration(seconds: 10));
      return null;
    } catch (e) {
      return _clean(e);
    }
  }

  Future<Map<String, dynamic>> board() async {
    if (_demo) return demoBoard;
    return await _cloud.rpc(
      'battle_board',
      const {},
      const Duration(seconds: 10),
    ) as Map<String, dynamic>;
  }

  /// 段位詳細：分數分布、各段位人數和勝率（supabase/08_對戰社交.sql 的 battle_tier_detail）
  Future<Map<String, dynamic>> tierDetail() async {
    if (_demo) return demoTierDetail;
    return await _cloud.rpc(
      'battle_tier_detail',
      const {},
      const Duration(seconds: 10),
    ) as Map<String, dynamic>;
  }

  /// 改對戰名稱。成功回傳 null，失敗回傳要顯示的原因
  Future<String?> rename(String name) async {
    final old = me;
    if (_demo && old != null) {
      _set(() => me = BattlePlayer({...old.raw, 'name': name}));
      return null;
    }
    try {
      final j = await _rpc('battle_set_name', {
        'p_name': name,
        'p_level': level,
      }) as Map<String, dynamic>;
      _set(() => me = BattlePlayer(j));
      return null;
    } catch (e) {
      return _clean(e);
    }
  }

  final Map<int, double> _pickMs = {};

  /// 離線：連不上伺服器時直接配電腦對手
  void goOffline() {
    LocalBattle.offline = true;
    _set(() {
      error = null;
      meFailed = false;
      me = BattlePlayer(LocalBattle.me());
    });
  }

  void _startOfflineMatch() {
    _reset(BattlePhase.room);
    _set(() {
      code = LocalBattle.code;
      roomMatch = LocalBattle.matchID;
      roomHost = roomGuest = guestReady = true;
      state = BattleState(LocalBattle.waiting(withBot: true));
    });
    final run = _run;
    unawaited(
      _wait(const Duration(milliseconds: 600)).then((_) {
        if (run == _run) unawaited(startRoom());
      }),
    );
  }

  Future<void> load() async {
    if (_demo) return;
    if (LocalBattle.offline) {
      _set(() => me = BattlePlayer(LocalBattle.me()));
      return;
    }
    if (!_cloud.signedIn) {
      _set(() => me = null);
      return;
    }
    unawaited(BattleRules.refresh().then((_) => _set(() {})));
    try {
      final j =
          await _rpc('battle_me', {'p_level': level}) as Map<String, dynamic>;
      _set(() {
        me = BattlePlayer(j);
        meFailed = false;
      });
    } catch (e) {
      _set(() {
        meFailed = true;
        error = '$e';
      });
    }
  }

  Future<void> find() async {
    if (LocalBattle.offline) return _startOfflineMatch();
    _reset(BattlePhase.searching);
    final run = _run;
    var failures = 0;
    while (run == _run) {
      try {
        final t = await _rpc('battle_find', {
          'p_level': level,
        }) as Map<String, dynamic>;
        if (run != _run) return;
        failures = 0;
        final id = t['match'] as String?;
        if (id != null) return await _poll(id, run);
        // 等待秒數沒變就不通知，免得配對中每秒整頁重建一次
        final w = t['waited'] as int? ?? waited;
        if (w != waited) _set(() => waited = w);
      } catch (e) {
        // 排位賽被暫停：回大廳顯示原因，不要當成連不上伺服器
        if ('$e'.contains('排位賽暫停中')) {
          if (run != _run) return;
          _reset(BattlePhase.home);
          return load();
        }
        if (++failures >= 4) return _fail(run, e);
      }
      await _wait(const Duration(seconds: 1));
    }
  }

  Future<void> createRoom() async {
    if (LocalBattle.offline) {
      _reset(BattlePhase.room);
      _set(() {
        code = LocalBattle.code;
        roomMatch = LocalBattle.matchID;
        state = BattleState(LocalBattle.waiting(withBot: false));
      });
      return;
    }
    _reset(BattlePhase.searching);
    final run = _run;
    try {
      final t = await _rpc('battle_create_room', {
        'p_level': level,
      }) as Map<String, dynamic>;
      if (run != _run) return;
      _set(() {
        code = t['code'] as String;
        roomMatch = t['match'] as String;
        phase = BattlePhase.room;
      });
      await _poll(t['match'] as String, run);
    } catch (e) {
      _fail(run, e);
    }
  }

  /// 房間裡等不到人：補一台電腦坐進房間，房主按「開始」才開始（不計分）。
  /// 舊版伺服器（09_房間等候室.sql 還沒更新）會馬上開始，輪詢會看到對戰開始
  Future<void> addBot() async {
    final id = roomMatch;
    if (id == null || addingBot || _demo) return;
    _set(() => addingBot = true);
    if (LocalBattle.offline) {
      await _wait(const Duration(seconds: 1));
      if (roomMatch == id) {
        _set(() {
          addingBot = false;
          roomGuest = guestReady = true;
          state = BattleState(LocalBattle.waiting(withBot: true));
        });
      }
      return;
    }
    try {
      await _rpc('battle_room_add_bot', {'p_match': id});
      // 電腦已經坐進房間：馬上顯示在座位上，不用等下一次輪詢
      if (roomMatch == id) {
        _set(() {
          addingBot = false;
          roomGuest = guestReady = true;
        });
      }
    } catch (e) {
      if (roomMatch == id) {
        _set(() {
          addingBot = false;
          error = _clean(e);
        });
      }
    }
  }

  /// 公開房間會出現在「公開房間」列表；私人房間只能用代碼、連結或 QR code 加入
  Future<void> setRoomPublic(bool v) async {
    final id = roomMatch;
    if (id == null || _demo) return;
    final old = roomPublic;
    _set(() => roomPublic = v);
    try {
      await _rpc('battle_room_set_public', {'p_match': id, 'p_public': v});
    } catch (e) {
      if (roomMatch == id) {
        _set(() {
          roomPublic = old;
          error = _clean(e);
        });
      }
    }
  }

  /// fromPublic：從「公開房間」列表加入，伺服器會再確認房間還是公開的（房主可能剛改成私人）
  Future<void> join(String roomCode, {bool fromPublic = false}) async {
    _reset(BattlePhase.searching);
    final run = _run;
    try {
      final t = await _rpc(fromPublic ? 'battle_join_public' : 'battle_join', {
        'p_code': roomCode,
        'p_level': level,
      }) as Map<String, dynamic>;
      if (run != _run) return;
      // 新版伺服器：先進等候室，按「準備」後等房主開始；舊版伺服器一加入就開打
      if (t['lobby'] == true) {
        _set(() {
          code = roomCode.toUpperCase();
          roomMatch = t['match'] as String;
          roomHost = false;
          roomGuest = true;
          phase = BattlePhase.room;
        });
      }
      await _poll(t['match'] as String, run);
    } catch (e) {
      _fail(run, e);
    }
  }

  /// 房客：準備／取消準備
  Future<void> setReady(bool v) async {
    final id = roomMatch;
    if (id == null || roomHost || _demo) return;
    _set(() => guestReady = v);
    try {
      await _rpc('battle_room_ready', {'p_match': id, 'p_ready': v});
    } catch (e) {
      if (roomMatch == id) _set(() => error = _clean(e));
    }
  }

  /// 房主：房客準備好了就開始
  Future<void> startRoom() async {
    final id = roomMatch;
    if (id == null || !roomHost || roomBusy || _demo) return;
    if (LocalBattle.offline) {
      final run = _run;
      _pickMs.clear();
      unawaited(
        LocalBattle.play(
          pick: (n) => picks[n] == null ? null : (picks[n]!, _pickMs[n] ?? 0),
          apply: (m) => _apply(BattleState(m), _local, run),
          alive: () => run == _run && !_closed,
        ),
      );
      return;
    }
    _set(() => roomBusy = true);
    try {
      await _rpc('battle_room_start', {'p_match': id});
    } catch (e) {
      if (roomMatch == id) _set(() => error = _clean(e));
    } finally {
      if (roomMatch == id) _set(() => roomBusy = false);
    }
  }

  /// 房主：請房客離開（這個人之後不能再加入這個房間）
  Future<void> kickGuest() async {
    final id = roomMatch;
    if (id == null || !roomHost || _demo) return;
    try {
      await _rpc('battle_room_kick', {'p_match': id});
      if (roomMatch == id) _set(() => roomGuest = guestReady = false);
    } catch (e) {
      if (roomMatch == id) _set(() => error = _clean(e));
    }
  }

  /// 房主：邀請好友，好友的 App 會跳出邀請。沒回應或拒絕後可以再邀請
  Future<void> invite(String pid) async {
    final id = roomMatch;
    if (id == null || !roomHost) return;
    final before = invites[pid];
    _set(() {
      invites[pid] = 'sent';
      _invitedAt[pid] = DateTime.now();
      error = null;
    });
    if (_demo) return;
    try {
      await _rpc('battle_room_invite', {'p_match': id, 'p_pid': pid});
    } catch (e) {
      if (roomMatch == id) {
        _set(() {
          _invitedAt.remove(pid);
          before == null ? invites.remove(pid) : invites[pid] = before;
          error = _clean(e);
        });
      }
    }
  }

  /// 房主：對方看到了沒、拒絕還是接受（supabase/47_好友上線與邀請.sql）；舊伺服器沒有就不問
  Future<void> loadInvites() async {
    final id = roomMatch;
    if (id == null || !roomHost || _demo || _noInviteStatus) return;
    try {
      final asked = DateTime.now();
      final list = await _rpc('battle_room_invites', {'p_match': id}) as List;
      if (roomMatch != id) return;
      _set(() {
        for (final x in list.cast<Map<String, dynamic>>()) {
          final pid = x['pid'] as String;
          // 問的途中又按了一次邀請：以剛按的為準
          if (_invitedAt[pid]?.isAfter(asked) ?? false) continue;
          invites[pid] = x['status'] as String;
        }
      });
    } on CloudFailure catch (e) {
      if (e.message.contains('尚未開通')) _noInviteStatus = true;
    } catch (_) {}
  }

  Future<void> _poll(String id, int run) async {
    var failures = 0;
    while (run == _run) {
      try {
        final sent = _local;
        // 等候室用 battle_room_state（多帶房客準備的狀態），開打後用 battle_state
        final lobby = phase == BattlePhase.room && !_noLobby;
        final j = await _rpc(lobby ? 'battle_room_state' : 'battle_state', {
          'p_match': id,
        }) as Map<String, dynamic>;
        failures = 0;
        if (j['lobby'] case final Map<String, dynamic> l when run == _run) {
          roomHost = l['host'] as bool? ?? roomHost;
          roomGuest = l['guest'] as bool? ?? false;
          // 房客自己按的準備以本機為準，伺服器回來的舊值不要蓋掉
          if (roomHost) guestReady = l['ready'] as bool? ?? false;
        }
        final s = BattleState(j);
        _apply(s, sent, run);
        if (s.status == 'finished') return;
      } catch (e) {
        // 被房主請離開、或已經不在房間裡：不用再試
        final m = _clean(e);
        if (m.contains('請你離開') || m.contains('已經離開這個房間')) return _fail(run, m);
        // 伺服器還沒執行 09_房間等候室.sql：退回舊的輪詢，不算失敗
        // 伺服器還沒執行 09_房間等候室.sql：退回舊的輪詢（cloud.dart 寫「還沒開通」，iOS 寫「尚未開通」）
        if ((m.contains('還沒開通') || m.contains('尚未開通')) &&
            phase == BattlePhase.room &&
            !_noLobby) {
          _noLobby = true;
          continue;
        }
        if (++failures >= 16) return _fail(run, e);
      }
      await _wait(_nextPoll());
    }
  }

  /// 平常每 0.5 秒問一次；下一題快能拿到（開始前 1 秒）或時間快到時提早問，倒數才不會停在 1
  Duration _nextPoll() {
    final s = state;
    if (s == null || s.status != 'playing') return pollEvery;
    final now = serverNow;
    final marks = [
      if (s.starts != null) s.starts! - 900,
      if (s.ends != null) s.ends! + 60,
    ].where((m) => m > now);
    if (marks.isEmpty) return pollEvery;
    final ms = (marks.reduce((a, b) => a < b ? a : b) - now).clamp(
      80,
      pollEvery.inMilliseconds.toDouble(),
    );
    return Duration(milliseconds: ms.round());
  }

  void _apply(BattleState s, double sent, int run) {
    // 答案和輪詢同時在路上時，晚到的舊狀態不能蓋掉新的
    if (run != _run || s.now < (state?.now ?? 0)) return;
    final received = _local;
    if (received - sent < _bestTrip) {
      _bestTrip = received - sent;
      _clockOffset = s.now - (sent + received) / 2;
    }
    final q = s.question;
    final fresh = q != null && q.n != current?.n;
    if (fresh) {
      previous = current;
      current = q;
    }
    state = s;
    _autoReport(s);
    if (fresh) _autoplay(q, s.starts, run);
    if (s.status == 'playing') {
      phase = BattlePhase.playing;
    } else if (s.status == 'finished' &&
        s.result != null &&
        phase != BattlePhase.finished) {
      if (phase == BattlePhase.room || phase == BattlePhase.rematch) {
        final guest = phase == BattlePhase.room && !roomHost;
        _reset(BattlePhase.home);
        if (guest) _set(() => error = '房主已關閉房間');
        return;
      }
      // 最後一題的答案先留在畫面上一下，再進結果頁
      final played = s.last != null && s.result!.reason == 'score';
      unawaited(_showResult(played ? resultDelay : Duration.zero, run));
    }
    if (!_closed) notifyListeners();
  }

  Future<void> _showResult(Duration delay, int run) async {
    await _wait(delay);
    if (run != _run) return;
    _set(() => phase = BattlePhase.finished);
    await load();
    _autoNext(run);
    final s = state;
    if (s != null && (s.result?.canRematch ?? false)) {
      await _watchRematch(s.id, run);
    }
  }

  /// 朋友對戰結束後繼續更新結果，結果頁才看得到「朋友想再來一場」
  Future<void> _watchRematch(String id, int run) async {
    while (run == _run && phase == BattlePhase.finished) {
      await _wait(const Duration(seconds: 2));
      if (run != _run || phase != BattlePhase.finished) return;
      try {
        final j =
            await _rpc('battle_state', {'p_match': id}) as Map<String, dynamic>;
        if (run == _run && phase == BattlePhase.finished) {
          _set(() => state = BattleState(j));
        }
      } catch (_) {}
    }
  }

  /// 再來一場：先按的人等朋友，後按的人一按就開始
  Future<void> rematch() async {
    final id = state?.id;
    if (id == null) return;
    _reset(BattlePhase.searching);
    final run = _run;
    try {
      final t =
          await _rpc('battle_rematch', {'p_match': id}) as Map<String, dynamic>;
      if (run != _run) return;
      if (t['waiting'] == true) _set(() => phase = BattlePhase.rematch);
      await _poll(t['match'] as String, run);
    } catch (e) {
      _fail(run, e);
    }
  }

  void answer(int i) {
    final s = state, q = current, starts = s?.starts;
    if (s == null ||
        q == null ||
        starts == null ||
        q.n != s.round ||
        picks.containsKey(q.n)) {
      return;
    }
    _set(() => picks[q.n] = i);
    final run = _run, sent = _local;
    final ms = (serverNow - starts).round().clamp(0, 10000);
    if (LocalBattle.offline) {
      _pickMs[q.n] = ms.toDouble();
      return;
    }
    unawaited(
      _cloud
          .rpc('battle_answer', {
            'p_match': s.id,
            'p_round': q.n,
            'p_pick': i,
            'p_ms': ms,
          })
          .then(
            (j) => _apply(BattleState(j as Map<String, dynamic>), sent, run),
          )
          .catchError((Object e) => debugPrint('送出答案失敗：$e')),
    );
  }

  int _reported = 0, _games = 0, _wins = 0;

  /// 自動對戰：開始配對下一場
  void autoFind() {
    if (BattleAutoplay.delay == null) return;
    if (!_cloud.signedIn) return BattleAutoplay.log('尚未登入，無法對戰。請先在 App 內登入');
    _games++;
    BattleAutoplay.log('—— 第 $_games 場：開始配對 ——');
    _reported = 0;
    unawaited(find());
  }

  void _autoNext(int run) {
    if (BattleAutoplay.delay == null) return;
    unawaited(
      _wait(const Duration(seconds: 5)).then((_) {
        if (phase == BattlePhase.finished) autoFind();
      }),
    );
  }

  void _autoplay(BattleQuestion q, double? starts, int run) {
    final delay = BattleAutoplay.delay;
    if (delay == null) return;
    final options = [
      for (var i = 0; i < q.options.length; i++)
        '${String.fromCharCode(65 + i)} ${q.options[i]}',
    ].join('  ');
    final pick = BattleAutoplay.rightOption(q);
    if (pick == null) {
      return BattleAutoplay.log('第 ${q.n} 題：${q.prompt}｜$options｜字典判斷不出答案，不作答');
    }
    final wait = (starts ?? serverNow) + delay * 1000 - serverNow;
    unawaited(
      _wait(Duration(milliseconds: wait > 0 ? wait.round() : 0)).then((_) {
        if (run != _run) return;
        answer(pick);
        BattleAutoplay.log(
          '第 ${q.n} 題：${q.prompt}｜$options｜選 ${String.fromCharCode(65 + pick)} ${q.options[pick]}',
        );
      }),
    );
  }

  void _autoReport(BattleState s) {
    if (BattleAutoplay.delay == null) return;
    final o = s.opponent;
    if (_reported == 0 && o != null) {
      _reported = -1;
      BattleAutoplay.log(
        '配對到 ${o.name}（${o.tierText}・${o.rating}），${s.rated ? '排位' : '不計分'}',
      );
    }
    final l = s.last;
    if (l != null && l.n > math.max(_reported, 0)) {
      _reported = l.n;
      final mine = l.points > 0
          ? '答對 +${l.points}'
          : l.pick == null
          ? '未作答'
          : '答錯（正解 ${l.term} ${l.zh}）';
      BattleAutoplay.log(
        '　→ $mine｜對手 +${l.opponentPoints}｜比分 ${s.you.score} : ${s.opponent?.score ?? 0}',
      );
    }
    final r = s.result;
    if (s.status == 'finished' && r != null && _reported != 1 << 30) {
      _reported = 1 << 30;
      if (r.outcome == 'win') _wins++;
      final word =
          const {'win': '贏了', 'loss': '輸了', 'draw': '平手'}[r.outcome] ??
          r.outcome;
      final delta = r.delta > 0 ? '+${r.delta}' : '${r.delta}';
      BattleAutoplay.log(
        '結果：$word（${r.reason}），積分 $delta → ${s.you.rating + r.delta}｜目前 $_wins 勝 / $_games 場，5 秒後下一場',
      );
    }
  }

  /// 房間等候和再來一場等待的「離開／取消」：和 iOS leaveRoom 相同，
  /// 不管比賽有沒有結束都送 battle_quit（再來一場等待時比賽已經 finished）
  Future<void> leaveRoom() async {
    final id = state?.id;
    _reset(BattlePhase.home);
    if (LocalBattle.offline) return;
    try {
      if (id != null) await _rpc('battle_quit', {'p_match': id});
    } catch (e) {
      debugPrint('離開房間失敗：$e');
    }
  }

  /// 離開目前的畫面。對戰進行中離開算輸
  Future<void> leave() async {
    final id = state?.status == 'finished' ? null : state?.id;
    final searching = phase == BattlePhase.searching;
    _reset(BattlePhase.home);
    if (LocalBattle.offline) return;
    try {
      if (id != null) {
        await _rpc('battle_quit', {'p_match': id});
      } else if (searching) {
        await _rpc('battle_cancel_find');
      }
    } catch (e) {
      debugPrint('離開對戰失敗：$e');
    }
    await load();
  }

  @override
  void dispose() {
    _closed = true;
    _run++;
    super.dispose();
  }

  /// 不連伺服器，直接顯示某個畫面（測試截圖用）
  @visibleForTesting
  void demo(String step) {
    _demo = true;
    final result = step == 'result';
    final q = {
      'n': 3,
      'to_zh': true,
      'prompt': 'persuade',
      'options': ['說服', '猶豫', '承認', '避免'],
      'pos': 'v.',
    };
    final now = _local;
    me = BattlePlayer({
      'name': 'HowWeiChi',
      'pid': 'demo-me',
      'rating': 1218,
      'tier': 3,
      'tier_name': '至尊星耀',
      'tier_from': 1200,
      'tier_next': 1400,
      'next_name': '無雙卷哥',
      'season': '2026 S6',
      'open': true,
      'free_left': 7,
      'wins': 7,
      'losses': 4,
      'draws': 1,
    });
    if (step == 'home') return;
    if (step == 'search') {
      phase = BattlePhase.searching;
      waited = 6;
      searchStarted = DateTime.now().subtract(const Duration(seconds: 6));
      return;
    }
    // room：房主還在等人；lobby：房客已經加入並準備好（截圖用）
    if (step == 'room' || step == 'lobby') {
      phase = BattlePhase.room;
      code = 'K7Q3';
      roomMatch = 'demo';
      if (step == 'lobby') {
        roomGuest = guestReady = true;
        state = BattleState({
          'id': 'demo',
          'status': 'waiting',
          'rated': false,
          'round': 0,
          'now': now,
          'you': {
            'name': 'HowWeiChi',
            'pid': 'demo-me',
            'rating': 1218,
            'tier': 3,
            'tier_name': '至尊星耀',
          },
          'opponent': {
            'name': '柚子',
            'pid': 'd2',
            'rating': 1342,
            'tier': 3,
            'tier_name': '至尊星耀',
          },
        });
      }
      return;
    }
    if (step == 'boss') {
      state = BattleState({
        'id': 'demo',
        'status': 'playing',
        'rated': true,
        'round': 1,
        'now': now,
        'boss': '我要把你當掉',
        'you': {
          'name': 'HowWeiChi',
          'pid': 'demo-me',
          'rating': 1218,
          'tier': 3,
          'tier_name': '至尊星耀',
          'score': 0,
        },
        'opponent': {
          'name': '優質霸王',
          'pid': 'demo-boss',
          'rating': 9999,
          'tier': 6,
          'tier_name': '扛不住',
          'score': 0,
        },
        'starts': now + 8000,
        'ends': now + 16000,
      });
      phase = BattlePhase.playing;
      return;
    }
    final reveal = step == 'reveal';
    if (reveal) picks[3] = 0;
    current = BattleQuestion(q);
    state = BattleState({
      'id': 'demo',
      'status': result ? 'finished' : 'playing',
      'rated': true,
      'round': reveal ? 4 : 3,
      'now': now,
      'you': {
        'name': 'HowWeiChi',
        'pid': 'demo-me',
        'rating': 1218,
        'tier': 3,
        'tier_name': '至尊星耀',
        'score': result ? 705 : 188,
      },
      'opponent': {
        'name': '柚子',
        'pid': 'demo-opp',
        'rating': 1236,
        'tier': 3,
        'tier_name': '至尊星耀',
        'score': result ? 612 : 170,
      },
      'rounds': 10,
      'round_ms': 10000,
      'starts': reveal ? now + 60000 : now - 3200,
      'ends': reveal ? now + 70000 : now + 600000,
      'opponent_answered': true,
      if (!reveal) 'question': q,
      if (reveal)
        'last': {
          'n': 3,
          'answer': 0,
          'pick': 0,
          'points': 84,
          'opponent_points': 0,
        },
      if (result)
        'result': {
          'outcome': 'win',
          'reason': 'score',
          'delta': 27,
          'breakdown': [
            {'label': '基本', 'value': 20},
            {'label': '對手較強', 'value': 2},
            {'label': '表現', 'value': 3},
            {'label': '3 連勝', 'value': 2},
          ],
          'tier_from': 1200,
          'tier_next': 1400,
          'next_name': '無雙卷哥',
          'words': [
            {'term': 'persuade', 'zh': '說服', 'right': true},
            {'term': 'reluctant', 'zh': '不情願的', 'right': false},
            {'term': 'abandon', 'zh': '放棄', 'right': true},
            {'term': 'vivid', 'zh': '生動的', 'right': true},
            {'term': 'scarce', 'zh': '稀少的', 'right': false},
          ],
        },
    });
    phase = result ? BattlePhase.finished : BattlePhase.playing;
  }

  /// 示範模式的段位詳細（截圖用，數字是假的）
  static final demoTierDetail = <String, dynamic>{
    'season': '2026 S6',
    'season_end': '2026-12-31',
    'players': 214,
    'tiers': [
      {
        'index': 1,
        'name': '尊貴鉑金',
        'from': 0,
        'next': 1100,
        'win': 28,
        'loss': 14,
        'reset': 900,
        'players': 52,
        'win_rate': 0.333,
        'estimated': true,
      },
      {
        'index': 2,
        'name': '永恆鑽石',
        'from': 1100,
        'next': 1200,
        'win': 25,
        'loss': 17,
        'reset': 1000,
        'players': 61,
        'win_rate': 0.405,
        'estimated': true,
      },
      {
        'index': 3,
        'name': '至尊星耀',
        'from': 1200,
        'next': 1400,
        'win': 20,
        'loss': 20,
        'reset': 1100,
        'players': 58,
        'win_rate': 0.5,
        'estimated': true,
      },
      {
        'index': 4,
        'name': '無雙卷哥',
        'from': 1400,
        'next': 1600,
        'win': 18,
        'loss': 22,
        'reset': 1200,
        'players': 27,
        'win_rate': 0.55,
        'estimated': true,
      },
      {
        'index': 5,
        'name': '璀璨卷王',
        'from': 1600,
        'next': 1800,
        'win': 16,
        'loss': 24,
        'reset': 1300,
        'players': 12,
        'win_rate': 0.6,
        'estimated': true,
      },
      {
        'index': 6,
        'name': '傳奇卷神',
        'from': 1800,
        'next': null,
        'win': 15,
        'loss': 25,
        'reset': 1400,
        'players': 4,
        'win_rate': 0.625,
        'estimated': true,
      },
    ],
    'histogram': [
      for (final (b, n) in const [
        (900, 6),
        (950, 9),
        (1000, 15),
        (1050, 22),
        (1100, 30),
        (1150, 31),
        (1200, 27),
        (1250, 18),
        (1300, 9),
        (1350, 4),
        (1400, 10),
        (1450, 8),
        (1500, 5),
        (1550, 4),
        (1600, 5),
        (1650, 4),
        (1700, 2),
        (1750, 1),
        (1800, 2),
        (1850, 2),
      ])
        {'from': b, 'n': n},
    ],
    'me': {
      'rating': 1218,
      'games': 12,
      'wins': 7,
      'losses': 4,
      'draws': 1,
      'win_rate': 0.583,
      'percentile': 0.551,
    },
  };

  static final demoBoard = <String, dynamic>{
    'season': '2026 S6',
    'previous': '2026 S5',
    'has_previous': false,
    'min_games': 60,
    'live_min_games': 10,
    'current': {
      'top': [
        {
          'rank': 1,
          'name': '單字狂人',
          'pid': 'd1',
          'rating': 1684,
          'tier_name': '璀璨卷王',
          'win_rate': 0.71,
        },
        {
          'rank': 2,
          'name': '柚子',
          'pid': 'd2',
          'rating': 1522,
          'tier_name': '無雙卷哥',
          'win_rate': 0.66,
        },
        {
          'rank': 3,
          'name': '匿名玩家',
          'pid': null,
          'rating': 1407,
          'tier_name': '無雙卷哥',
          'win_rate': 0.63,
        },
        {
          'rank': 4,
          'name': 'HowWeiChi',
          'pid': 'demo-me',
          'rating': 1218,
          'tier_name': '至尊星耀',
          'win_rate': 0.58,
          'me': true,
        },
      ],
      'me': {
        'rank': 4,
        'rating': 1218,
        'tier_name': '至尊星耀',
        'win_rate': 0.58,
        'games': 12,
      },
    },
    'last': {
      'top': [
        {
          'rank': 1,
          'name': '單字狂人',
          'pid': 'd1',
          'rating': 2214,
          'tier_name': '傳奇卷神',
          'win_rate': 0.71,
        },
        {
          'rank': 2,
          'name': '柚子',
          'pid': 'd2',
          'rating': 1987,
          'tier_name': '傳奇卷神',
          'win_rate': 0.66,
        },
      ],
      'me': null,
    },
  };
}

// MARK: 畫面

class BattlePage extends StatefulWidget {
  const BattlePage({super.key, this.model, this.joinCode});
  final BattleModel? model;

  /// 從房間連結、公開房間或好友打開：一進來就加入這個房間
  final String? joinCode;

  /// 開著幾個對戰頁（friends.dart 的 listenForInvites 用 inMatch 判斷要不要跳好友邀請）
  static int open = 0;
  static final Set<_BattlePageState> _pages = {};

  /// 正在配對、在房間裡、對戰中或在做程度測驗：這時不跳好友邀請。只停在對戰首頁時照樣跳
  static bool get inMatch => _pages.any(
    (s) => s._placing || s._model == null || s._m.phase != BattlePhase.home,
  );

  /// 好友邀請按「加入」：已經開著對戰首頁就直接在這頁加入房間，不再疊一個對戰頁
  static bool joinFromOpenPage(String code) {
    for (final s in _pages) {
      if (s.mounted &&
          !s._placing &&
          s._model != null &&
          s._m.phase == BattlePhase.home) {
        // 對戰首頁上面開著好友、公開房間之類的頁面：先關掉，才看得到房間
        final route = ModalRoute.of(s.context);
        if (route != null) {
          Navigator.of(
            s.context,
            rootNavigator: true,
          ).popUntil((r) => r == route);
        }
        unawaited(s._m.join(code));
        return true;
      }
    }
    return false;
  }

  @override
  State<BattlePage> createState() => _BattlePageState();
}

class _BattlePageState extends State<BattlePage> {
  /// 第一次對戰前每個人都要做完 18 題程度測驗，積分才會從自己的程度開始
  // 沒登入先看到登入限制，登入後才需要測程度
  late bool _placing =
      widget.model == null &&
      !AppSettings.shared.levelTested &&
      Cloud.shared.signedIn;
  BattleModel? _model;
  BattleModel get _m => _model!;

  @override
  void initState() {
    super.initState();
    BattlePage.open++;
    BattlePage._pages.add(this);
    Cloud.shared.addListener(_signedInChanged);
    if (!_placing) {
      _start();
    } else if (Cloud.shared.signedIn) {
      // 這個帳號可能在別支手機做過程度測驗：先問伺服器，做過就不用重測
      unawaited(
        Cloud.shared.loadAccount().then((_) {
          if (mounted && _placing && AppSettings.shared.levelTested) {
            setState(() => _placing = false);
            _start();
          }
        }),
      );
    }
  }

  /// 這次暫停跳過提示了沒
  String? _lockShown;

  Future<void> _noticeRankLock() async {
    final me = _m.me, why = me?.rankedLock;
    if (why == null || _m.phase != BattlePhase.home) return;
    final key = me!.rankedLockedAt ?? why;
    if (key == _lockShown) return;
    _lockShown = key;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted || prefs.getString('rankLockSeen') == key) return;
    await showAlert(
      context,
      '排位賽已暫停',
      message: why,
      actions: const [AlertAction('知道了', bold: true)],
    );
    await prefs.setString('rankLockSeen', key);
  }

  void _start() {
    _model = widget.model ?? BattleModel();
    _m.addListener(_noticeRankLock);
    unawaited(
      _m.load().then((_) {
        if (mounted) unawaited(_noticeRankLock());
        if (mounted && widget.model == null && _m.me?.retest == true) {
          unawaited(_retest());
          return;
        }
        final join = widget.joinCode;
        if (mounted && join != null && _m.phase == BattlePhase.home) {
          unawaited(_m.join(join));
          return;
        }
        if (mounted &&
            BattleAutoplay.delay != null &&
            _m.phase == BattlePhase.home) {
          _m.autoFind();
        }
      }),
    );
  }

  /// 伺服器要重新測程度：還沒測就先測；測完（levelRetest 和 levelTested 都是 true）就把新的程度送出去
  Future<void> _retest() async {
    final s = AppSettings.shared;
    if (s.levelRetest && s.levelTested) {
      try {
        await Cloud.shared.rpc('battle_retest_done', {
          'p_level': int.tryParse(s.level) ?? 3,
        }, const Duration(seconds: 10));
        s.update((x) => x.levelRetest = false);
        await _m.load();
      } catch (e) {
        _m.error = '$e';
        await _m.load();
      }
      return;
    }
    s.update((x) {
      x.levelTested = false;
      x.levelRetest = true;
    });
    if (!mounted) return;
    final old = _model;
    setState(() {
      _model = null;
      _placing = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
  }

  void _signedInChanged() {
    if (_model?.phase != BattlePhase.home) return;
    unawaited(_m.load());
    if (widget.model != null ||
        !Cloud.shared.signedIn ||
        AppSettings.shared.levelTested) {
      return;
    }
    // 剛登入、帳號上也沒測過程度：補測
    unawaited(
      Cloud.shared.loadAccount().then((_) {
        final old = _model;
        if (!mounted ||
            old == null ||
            old.phase != BattlePhase.home ||
            AppSettings.shared.levelTested) {
          return;
        }
        setState(() {
          _model = null;
          _placing = true;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
      }),
    );
  }

  @override
  void dispose() {
    BattlePage.open--;
    BattlePage._pages.remove(this);
    Cloud.shared.removeListener(_signedInChanged);
    _model?.dispose();
    super.dispose();
  }

  Widget _placement() {
    final p = Palette.of(context);
    return ColoredBox(
      color: p.bg,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              pageX,
              MediaQuery.of(context).padding.top + 6,
              pageX,
              0,
            ),
            // iOS：左上角關閉、標題置中，說明在下一行
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 52),
                      child: Text(
                        '對戰前請先完成程度測驗',
                        textAlign: TextAlign.center,
                        style: ts(F.headline, w: w6),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: CircleBtn(
                        icon: SFIcons.xmark,
                        size: 44,
                        label: '關閉',
                        onTap: () => Navigator.of(context).maybePop(),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  AppSettings.shared.levelRetest
                      ? '重新作答 18 題，本季積分將依新的程度重新起算。'
                      : '完成 18 題後，積分將依您的程度起算。',
                  style: ts(F.sub, c: p.sec),
                ),
              ],
            ),
          ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: OnboardingView(
                testOnly: true,
                onTested: (_) => setState(() {
                  _placing = false;
                  _start();
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _askLeave() => showAlert(
    context,
    '離開此場對戰？',
    message: '對戰進行中離開將判定落敗。',
    actions: [
      AlertAction(
        '離開並判負',
        destructive: true,
        onTap: () => unawaited(_m.leave()),
      ),
      const AlertAction('繼續對戰'),
    ],
  );

  // 出錯或讀不到資料：整頁只有「重試」，跟 iOS 一致
  Widget _retryCover(String msg) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '無法連線至伺服器',
              textAlign: TextAlign.center,
              style: ts(F.headline, w: w6, c: Palette.of(context).ink),
            ),
            const SizedBox(height: 8),
            Text(
              '是否開始離線模式？離線時對手為電腦，題目取自 App 內建字典，不計段位與排行。',
              textAlign: TextAlign.center,
              style: ts(F.sub, c: Palette.of(context).sec),
            ),
            const SizedBox(height: 16),
            PrimaryButton(label: '開始離線模式', onTap: _m.goOffline),
            const SizedBox(height: 12),
            Tap(
              onTap: () {
                _m.error = null;
                unawaited(_m.load());
              },
              child: Text(
                '重試',
                style: ts(F.headline, w: w6, c: Palette.of(context).accent),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => _placing
      ? _placement()
      : ListenableBuilder(
          listenable: _m,
          builder: (context, _) {
            final err = _m.error;
            final playing = _m.phase == BattlePhase.playing;
            return PopScope(
              canPop: !playing,
              onPopInvokedWithResult: (popped, _) {
                if (!popped && playing) _askLeave();
              },
              child:
                  (!LocalBattle.offline &&
                      (err != null || (_m.me == null && _m.meFailed)))
                  ? _retryCover(err ?? '無法連線至伺服器，請重試')
                  : switch (_m.phase) {
                      BattlePhase.home => _Home(model: _m),
                      BattlePhase.searching => _Searching(model: _m),
                      BattlePhase.room => _Room(model: _m),
                      BattlePhase.rematch => _RematchWait(model: _m),
                      BattlePhase.playing => _Game(
                        model: _m,
                        onLeave: _askLeave,
                      ),
                      BattlePhase.finished => _Result(model: _m),
                    },
            );
          },
        );
}

class _Home extends StatefulWidget {
  const _Home({required this.model});
  final BattleModel model;
  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  final _code = TextEditingController();
  // 主題橫幅：打開時讀一次，快取約 6 小時（battle_season.dart）
  BattleSeasonBundle? _season;

  @override
  void initState() {
    super.initState();
    BattleSeasonStore.bundle().then((b) {
      if (mounted) setState(() => _season = b);
    });
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  String get _clean =>
      _code.text.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final m = widget.model;
    final me = m.me;
    final canJoin = _clean.length == 4;
    // iOS：大標題在左、關閉鈕在右上
    return LargePage(
      title: '單字對戰',
      actions: [
        BarIcon(
          icon: SFIcons.xmark,
          label: '關閉',
          onTap: () => Navigator.of(context).maybePop(),
        ),
      ],
      slivers: Cloud.shared.signedIn || me != null
          ? [
              if (me?.seasonNotice != null)
                Sec(
                  children: [
                    RowTile(
                      leading: Icon(
                        SFIcons.moonStarsFill,
                        size: 21,
                        color: p.ink,
                      ),
                      title: me!.seasonNotice,
                      titleStyle: ts(F.sub, w: w6, c: p.ink),
                    ),
                  ],
                ),
              if (_season != null)
                Sec(children: [BattleSeasonBanner(bundle: _season!)]),
              // 排位賽：戰績、開始配對、賽季排行包在同一個 section，說明放在 section 下方
              Sec(
                header: me?.season == null ? '排位賽' : '${me!.season} 排位賽',
                footer: [
                  '一局 ${BattleRules.current.rounds} 題，每題 ${BattleRules.current.roundMs ~/ 1000} 秒，答錯不扣分。',
                  if (me?.freeLeft case final left?)
                    left > 0 ? '今日尚可對戰 $left 場。' : '今日免費場次已用盡。',
                ].join('\n'),
                children: [
                  if (me == null && m.meFailed)
                    RowTile(
                      title: '無法讀取積分，請再試一次',
                      titleColor: p.accent,
                      onTap: () => unawaited(m.load()),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: me == null
                          ? const SizedBox(
                              height: 96,
                              child: Center(child: CircularProgressIndicator()),
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    // 名稱和鉛筆佔掉剩下的寬度，段位才會貼齊右邊
                                    Expanded(
                                      child: Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              me.name,
                                              style: ts(
                                                F.headline,
                                                w: w6,
                                                c: p.ink,
                                              ),
                                            ),
                                          ),
                                          Semantics(
                                            button: true,
                                            label: '修改對戰名稱',
                                            child: Tap(
                                              onTap: () => presentSheet(
                                                context,
                                                (_) => RenamePage(
                                                  name: me.name,
                                                  save: m.rename,
                                                ),
                                                height:
                                                    MediaQuery.sizeOf(context)
                                                        .height *
                                                    .5,
                                              ),
                                              child: Padding(
                                                padding: const EdgeInsets.all(
                                                  8,
                                                ),
                                                child: Icon(
                                                  SFIcons.pencil,
                                                  size: 18,
                                                  color: p.accent,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    // 點段位看分數分布和勝率
                                    Tap(
                                      label: '${me.tierText}，查看段位詳細',
                                      onTap: () => pushPage(
                                        context,
                                        TierDetailPage(model: m),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 6,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            TierBadge(me.tier, size: 22),
                                            const SizedBox(width: 5),
                                            Text(
                                              me.tierText,
                                              style: ts(
                                                F.sub,
                                                w: w6,
                                                c: p.accent,
                                              ),
                                            ),
                                            Icon(
                                              SFIcons.chevronRight,
                                              size: 18,
                                              color: p.accent,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  '${me.rating}',
                                  style: ts(44, w: w7, c: p.ink, h: 1.15),
                                ),
                                const SizedBox(height: 8),
                                _TierProgress(
                                  rating: me.rating,
                                  from: me.tierFrom,
                                  next: me.tierNext,
                                  nextName: me.nextName,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${me.wins} 勝　${me.losses} 敗　${me.draws} 和',
                                  style: ts(F.sub, c: p.sec),
                                ),
                              ],
                            ),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (me?.rankedLock case final why?)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              '排位賽暫停中：$why',
                              style: ts(F.sub, c: p.sec),
                            ),
                          ),
                        PrimaryButton(
                          label: '開始配對',
                          icon: SFIcons.boltFill,
                          onTap:
                              me?.open == false ||
                                  me?.freeLeft == 0 ||
                                  me?.rankedLock != null
                              ? null
                              : () => unawaited(m.find()),
                        ),
                      ],
                    ),
                  ),
                  // 包一層，上面的分隔線才會從卡片邊開始（iOS 這條沒有縮到文字）
                  KeyedSubtree(
                    child: RowTile(
                      leading: Icon(
                        SFIcons.listNumber,
                        size: 21,
                        color: p.accent,
                      ),
                      title: '賽季排行',
                      chevron: true,
                      onTap: () => pushPage(context, BattleBoardPage(model: m)),
                    ),
                  ),
                ],
              ),
              Sec(
                header: '即時對戰',
                children: [
                  RowTile(
                    leading: Icon(
                      SFIcons.person2Fill,
                      size: 22,
                      color: p.accent,
                    ),
                    title: '建立房間',
                    onTap: () => unawaited(m.createRoom()),
                  ),
                  RowTile(
                    leading: Icon(SFIcons.globe, size: 22, color: p.accent),
                    title: '公開房間',
                    chevron: true,
                    onTap: () async {
                      final c = await pushPage<String>(
                        context,
                        const PublicRoomsPage(),
                      );
                      if (c != null) unawaited(m.join(c, fromPublic: true));
                    },
                  ),
                  RowTile(
                    leading: Icon(
                      SFIcons.person3Fill,
                      size: 22,
                      color: p.accent,
                    ),
                    title: '好友與群組',
                    chevron: true,
                    onTap: () => pushPage(context, const FriendsPage()),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 16, right: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _code,
                            textCapitalization: TextCapitalization.characters,
                            autocorrect: false,
                            enableSuggestions: false,
                            textInputAction: TextInputAction.join,
                            onChanged: (_) => setState(() {}),
                            onSubmitted: (_) {
                              if (_clean.length == 4) unawaited(m.join(_clean));
                            },
                            style: ts(F.body, c: p.ink),
                            decoration: InputDecoration(
                              hintText: '輸入 4 碼房間代碼',
                              hintStyle: ts(F.body, c: p.hint),
                              border: InputBorder.none,
                            ),
                          ),
                        ),
                        Tap(
                          onTap: canJoin
                              ? () => unawaited(m.join(_clean))
                              : null,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 12,
                            ),
                            child: Text('加入', style: ts(F.body, c: p.accent)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ]
          : [
              Sec(
                footer: '對手可看到名稱與積分，無法看到 Email。',
                children: [
                  RowTile(
                    title: '登入後即可對戰',
                    chevron: true,
                    onTap: () => pushPage(context, const AccountPage()),
                  ),
                ],
              ),
            ],
    );
  }
}

/// 改對戰名稱：單字對戰首頁和「好友與群組」共用
class RenamePage extends StatefulWidget {
  const RenamePage({super.key, required this.name, required this.save});
  final String name;

  /// 成功回傳 null，失敗回傳要顯示的原因
  final Future<String?> Function(String name) save;
  @override
  State<RenamePage> createState() => _RenamePageState();
}

class _RenamePageState extends State<RenamePage> {
  late final _name = TextEditingController(text: widget.name);
  bool _saving = false;
  String? _problem;

  String get _clean => _name.text.trim().replaceAll(RegExp(r'\s+'), ' ');
  bool get _valid => _clean.runes.length >= 2 && _clean.runes.length <= 12;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_valid || _saving) return;
    setState(() => _saving = true);
    final problem = await widget.save(_clean);
    if (!mounted) return;
    if (problem == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _saving = false;
      _problem = problem;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return NavPage(
      title: '對戰名稱',
      leading: BarIcon(
        icon: SFIcons.xmark,
        label: '取消',
        onTap: () => Navigator.of(context).pop(),
      ),
      actions: [
        if (_valid && !_saving)
          BarIcon(
            icon: SFIcons.checkmark,
            label: '確認',
            color: p.accent,
            onTap: () => unawaited(_save()),
          ),
      ],
      slivers: [
        Sec(
          footer: _problem ?? '2 到 12 個字。',
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _name,
                autofocus: true,
                autocorrect: false,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => unawaited(_save()),
                style: ts(F.body, c: p.ink),
                decoration: InputDecoration(
                  hintText: '對戰名稱',
                  hintStyle: ts(F.body, c: p.hint),
                  border: InputBorder.none,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 雷達波紋、等待時間和目前配對的積分範圍。時鐘用手機算，網路慢也會每秒跳
class _Searching extends StatefulWidget {
  const _Searching({required this.model});
  final BattleModel model;
  @override
  State<_Searching> createState() => _SearchingState();
}

class _SearchingState extends State<_Searching>
    with SingleTickerProviderStateMixin {
  /// 雷達和頭像跟著螢幕每一格動，但只重畫那兩塊；時鐘和搜尋範圍一秒才變一次，才重建文字。
  /// 以前每一格都 setState 整頁重建、重新排版所有文字，Android 上配對畫面的動畫會卡
  late final _t = ValueNotifier<double>(_elapsed);
  late final _sec = ValueNotifier<int>(_secOf(_t.value));
  late final Ticker _ticker = createTicker((_) {
    final t = _elapsed;
    _t.value = t;
    _sec.value = _secOf(t);
  });

  double get _elapsed =>
      DateTime.now().difference(widget.model.searchStarted).inMilliseconds /
      1000;
  static int _secOf(double t) => t.floor().clamp(0, 5999);

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    _sec.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final m = widget.model;
    final still = MediaQuery.disableAnimationsOf(context);
    final r = m.me?.rating;
    final name = m.me?.name ?? '';
    final avatar = Container(
      width: 76,
      height: 76,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle),
      child: Text(
        name.isEmpty ? '我' : name.characters.first,
        style: ts(30, w: w7, c: p.onAccent),
      ),
    );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Spacer(),
            ExcludeSemantics(
              child: RepaintBoundary(
                child: SizedBox(
                  width: 250,
                  height: 250,
                  child: CustomPaint(
                    painter: _Radar(t: still ? null : _t, color: p.accent),
                    child: Center(
                      child: still
                          ? avatar
                          : AnimatedBuilder(
                              animation: _t,
                              builder: (context, child) => Transform.scale(
                                scale: 1 + .04 * math.sin(_t.value * 4),
                                child: child,
                              ),
                              child: avatar,
                            ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              '正在尋找對手',
              style: ts(F.title2, w: w7, c: p.ink),
            ),
            const SizedBox(height: 6),
            ValueListenableBuilder<int>(
              valueListenable: _sec,
              builder: (context, sec, _) {
                final m = BattleRules.current;
                final w = m.start + m.grow * sec;
                final range = sec >= m.growS
                    ? '正在尋找實力相當的對手'
                    : (r != null
                          ? '積分 ${(r - w).clamp(0, 99999)}–${r + w}'
                          : '尋找積分相近的對手');
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}',
                      style: ts(F.title3, w: w6, c: p.accent),
                    ),
                    const SizedBox(height: 18),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: Container(
                        key: ValueKey(range),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        decoration: inkDecoration(p, fill: p.card, radius: 99),
                        child: Text(
                          range,
                          style: ts(F.sub, w: w6, c: p.sec),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            const Spacer(),
            PillButton(
              label: '取消',
              width: double.infinity,
              onTap: () => unawaited(m.leave()),
            ),
          ],
        ),
      ),
    );
  }
}

/// 三圈往外擴散的波紋加一道掃描光；t 是 null 時（減少動態效果）只畫靜止的圈。
/// t 一變就只重畫這一塊（repaint），不用重建整個畫面
class _Radar extends CustomPainter {
  _Radar({required this.t, required this.color}) : super(repaint: t);
  final ValueNotifier<double>? t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final t = this.t?.value;
    final c = size.center(Offset.zero);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (var i = 0; i < 3; i++) {
      final f = t == null ? .35 + i * .25 : (t / 2.4 + i / 3) % 1;
      canvas.drawCircle(
        c,
        (120 + 126 * f) / 2,
        ring..color = color.withValues(alpha: .5 * (1 - f)),
      );
    }
    canvas.drawCircle(c, 60, Paint()..color = color.withValues(alpha: .12));
    if (t != null) {
      // 角度要先換算回 0～2π：SweepGradient 的 startAngle／endAngle 超出這個範圍時，
      // Android 的 Skia 會把超出的部分當成透明，等待幾秒後掃描光就整個不見（iPhone 不會）。
      // 所以漸層固定畫在 0～sweep，再用 GradientRotation 轉到現在的角度。
      const sweep = .18 * 2 * math.pi;
      final a = (t * 150 * math.pi / 180) % (2 * math.pi);
      final rect = Rect.fromCircle(center: c, radius: 60);
      canvas.drawArc(
        rect,
        a - sweep,
        sweep,
        true,
        Paint()
          ..shader = SweepGradient(
            endAngle: sweep,
            colors: [color.withValues(alpha: 0), color.withValues(alpha: .55)],
            transform: GradientRotation(a - sweep),
          ).createShader(rect),
      );
    }
  }

  @override
  bool shouldRepaint(_Radar old) => old.t != t || old.color != color;
}

class _RematchWait extends StatelessWidget {
  const _RematchWait({required this.model});
  final BattleModel model;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Spacer(),
            const CircularProgressIndicator(),
            const SizedBox(height: 18),
            Text(
              '等待朋友按「再來一場」',
              style: ts(F.title3, w: w6, c: p.ink),
            ),
            const SizedBox(height: 10),
            Text(
              '朋友按下後即開始。朋友對戰不影響積分。',
              textAlign: TextAlign.center,
              style: ts(F.sub, c: p.sec),
            ),
            const Spacer(),
            PillButton(
              label: '取消',
              width: double.infinity,
              onTap: () => unawaited(model.leaveRoom()),
            ),
          ],
        ),
      ),
    );
  }
}

/// 房間：最上面是房間代碼和 QR code，接著是公開／私人開關、對戰等候（房客準備、房主開始）、
/// 邀請好友和加入電腦，最下面是關閉房間。和 iPhone 版 BattleRoom 相同。
class _Room extends StatefulWidget {
  const _Room({required this.model});
  final BattleModel model;
  @override
  State<_Room> createState() => _RoomState();
}

class _RoomState extends State<_Room> {
  List<Friend>? _friends;
  Timer? _refresh;

  @override
  void initState() {
    super.initState();
    if (!widget.model.roomHost) return;
    unawaited(_loadFriends());
    if (LocalBattle.offline || widget.model._demo) return;
    // 好友上線、離線和邀請的回覆要跟著更新
    _refresh = Timer.periodic(const Duration(seconds: 3), (_) {
      if (widget.model.roomGuest) return;
      unawaited(_loadFriends());
      unawaited(widget.model.loadInvites());
    });
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  /// 好友在邀請清單上的樣子：狀態文字、按鈕文字、能不能按
  ({String? note, String action, bool enabled}) _invite(Friend f) {
    final m = widget.model;
    final status = m.invites[f.pid];
    final note = switch (status) {
      'sent' => '已邀請，等待回覆',
      'seen' => '已看到邀請',
      'declined' => '已拒絕',
      'accepted' => '已接受',
      _ => f.statusText,
    };
    if (!f.canInvite) {
      return (
        note: status == null ? null : note,
        action: f.statusText!,
        enabled: false,
      );
    }
    if (m.justInvited(f.pid)) {
      return (note: note, action: '已邀請', enabled: false);
    }
    return (
      note: note,
      action: status == null ? '邀請' : '再次邀請',
      enabled: f.pid != null && !m.roomGuest,
    );
  }

  Future<void> _loadFriends() async {
    if (LocalBattle.offline) {
      setState(() => _friends = const []);
      return;
    }
    if (widget.model._demo) {
      setState(
        () => _friends = [
          Friend({
            'name': '柚子',
            'pid': 'd2',
            'rating': 1342,
            'tier': 3,
            'tier_name': '至尊星耀',
            'status': 'online',
          }),
          Friend({
            'name': '單字狂人',
            'pid': 'd1',
            'rating': 1684,
            'tier': 5,
            'tier_name': '璀璨卷王',
            'status': 'offline',
          }),
        ],
      );
      return;
    }
    try {
      final f = await Social.friends();
      if (mounted) setState(() => _friends = f);
    } catch (_) {
      // 重新整理失敗時留著上一次的清單
      if (mounted) setState(() => _friends ??= const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final m = widget.model;
    final code = m.code ?? '';
    final link = roomLink(code);
    final pub = m.roomPublic;
    final host = m.roomHost;
    final me = m.state?.you ?? m.me;
    final other = m.roomGuest || !host ? m.state?.opponent : null;
    final friends = _friends;
    final String status;
    if (!host) {
      status = m.guestReady ? '已準備完成，等待房主開始' : '準備完成後請按「準備」';
    } else if (other == null) {
      status = '等待朋友加入';
    } else {
      status = m.guestReady ? '${other.name} 已準備' : '等 ${other.name} 按準備';
    }
    return SafeArea(
      child: CustomScrollView(
        slivers: [
          const SliverToBoxAdapter(child: SizedBox(height: 12)),
          // 房間代碼：QR code 在左，代碼和分享在右
          Sec(
            footer: '房間對戰不影響積分',
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    if (code.isNotEmpty) QrView(data: link, size: 96),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('房間代碼', style: ts(F.sub, c: p.sec)),
                          SelectableText(
                            code,
                            style: ts(
                              36,
                              w: w7,
                              c: p.ink,
                              mono: true,
                            ).copyWith(letterSpacing: 4),
                          ),
                          const SizedBox(height: 8),
                          Builder(
                            builder: (c) => PillButton(
                              label: '分享',
                              icon: SFIcons.squareArrowUp,
                              height: 40,
                              width: 112,
                              onTap: () {
                                final box = c.findRenderObject() as RenderBox?;
                                unawaited(
                                  SharePlus.instance.share(
                                    ShareParams(
                                      text: '來捲字 JuanGo 和我對戰，房間代碼：$code\n$link',
                                      sharePositionOrigin: box == null
                                          ? null
                                          : box.localToGlobal(Offset.zero) &
                                                box.size,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (host)
            Sec(
              children: [
                RowTile(
                  leading: Icon(
                    pub ? SFIcons.globe : SFIcons.lockFill,
                    size: 21,
                    color: p.accent,
                  ),
                  title: pub ? '公開房間' : '私人房間',
                  subtitle: pub ? '所有人都能加入' : '僅持有代碼者可加入',
                  trailing: Switch.adaptive(
                    value: pub,
                    onChanged: m.roomMatch == null
                        ? null
                        : (v) => unawaited(m.setRoomPublic(v)),
                  ),
                ),
              ],
            ),
          // 對戰等候：和配對完成後的倒數畫面一樣，兩邊玩家中間是 VS
          Sec(
            header: '對戰',
            footer: status,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
                child: Row(
                  children: [
                    _Seat(
                      side: me,
                      mine: true,
                      tag: host ? '房主' : (m.guestReady ? '已準備' : '未準備'),
                      on: host || m.guestReady,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        'VS',
                        style: ts(24, w: FontWeight.w900, c: p.accent),
                      ),
                    ),
                    _Seat(
                      side: other,
                      mine: false,
                      tag: host ? (m.guestReady ? '已準備' : '未準備') : '房主',
                      on: !host || m.guestReady,
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: host
                    ? PrimaryButton(
                        label: m.roomBusy ? '開始中…' : '開始',
                        icon: SFIcons.playFill,
                        width: double.infinity,
                        onTap: other != null && m.guestReady && !m.roomBusy
                            ? () => unawaited(m.startRoom())
                            : null,
                      )
                    : PrimaryButton(
                        label: m.guestReady ? '取消準備' : '準備',
                        icon: m.guestReady ? SFIcons.xmark : SFIcons.checkmark,
                        width: double.infinity,
                        onTap: () => unawaited(m.setReady(!m.guestReady)),
                      ),
              ),
              if (host && other != null)
                RowTile(
                  title: '請 ${other.name} 離開',
                  titleColor: p.destructive,
                  onTap: () => confirmAction(
                    context,
                    '請 ${other.name} 離開房間？',
                    message: '對方之後將無法再加入此房間。',
                    label: '請他離開',
                    onConfirm: () => unawaited(m.kickGuest()),
                  ),
                ),
            ],
          ),
          if (host)
            Sec(
              header: '邀請好友',
              footer: friends == null || friends.isEmpty
                  ? null
                  : '好友開著 App 時才能邀請；未回應或拒絕後可再次邀請。',
              children: [
                if (friends == null)
                  const Padding(
                    padding: EdgeInsets.all(18),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (friends.isEmpty)
                  RowTile(
                    leading: Icon(SFIcons.personSlash, size: 21, color: p.sec),
                    title: '目前沒有好友',
                    subtitle: '至單字對戰首頁的「好友與群組」新增',
                    titleColor: p.sec,
                  ),
                for (final f in friends ?? const <Friend>[])
                  if (_invite(f) case final x)
                    RowTile(
                      title: f.name,
                      subtitle: [
                        f.tierText,
                        '${f.rating}',
                        if (x.note != null) x.note!,
                      ].join('・'),
                      trailing: Text(
                        x.action,
                        style: ts(
                          F.body,
                          w: w6,
                          c: x.enabled ? p.accent : p.sec,
                        ),
                      ),
                      onTap: x.enabled
                          ? () => unawaited(m.invite(f.pid!))
                          : null,
                    ),
                Opacity(
                  opacity: other != null ? .4 : 1,
                  child: RowTile(
                    leading: Icon(
                      SFIcons.desktopcomputer,
                      size: 21,
                      color: p.accent,
                    ),
                    title: m.addingBot ? '電腦加入中…' : '加入電腦',
                    titleColor: p.accent,
                    onTap: m.addingBot || m.roomMatch == null || other != null
                        ? null
                        : () => unawaited(m.addBot()),
                  ),
                ),
              ],
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(pageX, 8, pageX, 24),
              child: PillButton(
                label: host ? '關閉房間' : '離開房間',
                width: double.infinity,
                onTap: () => unawaited(m.leave()),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 等候室的一個位子：頭像、名字、段位；沒人時是「等待加入」
class _Seat extends StatelessWidget {
  const _Seat({
    required this.side,
    required this.mine,
    required this.tag,
    required this.on,
  });
  final BattleSide? side;
  final bool mine, on;

  /// 名字下面的小字：房主、已準備、未準備
  final String tag;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final x = side;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: inkDecoration(
          p,
          fill: Color.alphaBlend(p.fill, p.card),
          radius: Radii.lg,
        ),
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: x == null
                    ? Colors.transparent
                    : (mine ? p.accent : p.sec.withValues(alpha: .35)),
                shape: BoxShape.circle,
                border: x == null
                    ? Border.all(color: p.sec.withValues(alpha: .5), width: 1.5)
                    : null,
              ),
              child: Text(
                x == null || x.name.isEmpty ? '?' : x.name.characters.first,
                style: ts(24, w: w7, c: x != null && mine ? p.onAccent : p.sec),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              x?.name ?? '等待加入',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ts(F.sub, w: w6, c: x == null ? p.sec : p.ink),
            ),
            Text(
              x == null ? ' ' : '${x.tierText}・${x.rating}',
              maxLines: 1,
              style: ts(F.cap, c: p.sec),
            ),
            ...[
              const SizedBox(height: 4),
              Text(
                x == null ? ' ' : tag,
                style: ts(F.cap, w: w6, c: on ? p.accent : p.sec),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Game extends StatefulWidget {
  const _Game({required this.model, required this.onLeave});
  final BattleModel model;
  final VoidCallback onLeave;
  @override
  State<_Game> createState() => _GameState();
}

/// 倒數條跟著螢幕每一格重畫（高刷螢幕就是 90／120 Hz），整頁仍是每 0.1 秒更新
class _TimeBar extends StatefulWidget {
  const _TimeBar({
    required this.palette,
    required this.ends,
    required this.now,
    this.length = 10000,
  });
  final Palette palette;
  final double? ends;
  final double length;
  final double Function() now;
  @override
  State<_TimeBar> createState() => _TimeBarState();
}

class _TimeBarState extends State<_TimeBar>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) => setState(() {}));

  @override
  void initState() {
    super.initState();
    if (widget.ends != null) _ticker.start();
  }

  @override
  void didUpdateWidget(_TimeBar old) {
    super.didUpdateWidget(old);
    if (widget.ends == null && _ticker.isActive) _ticker.stop();
    if (widget.ends != null && !_ticker.isActive) _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette, ends = widget.ends;
    final left = ends == null
        ? 0.0
        : ((ends - widget.now()) / widget.length).clamp(0.0, 1.0);
    return Semantics(
      label: '剩餘 ${(left * widget.length / 1000).ceil()} 秒',
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: SquircleBorder(radius: 4)),
        child: LinearProgressIndicator(
          value: left,
          minHeight: 8,
          backgroundColor: p.accent.withValues(alpha: .14),
          color: left < .3 ? p.hsnuMagenta : p.accent,
        ),
      ),
    );
  }
}

class _GameState extends State<_Game> {
  late final Timer _tick;

  /// 已經播完隱藏電腦開場的那場對戰
  String? _bossDone;

  /// 開場色塊已經蓋滿畫面的那場對戰；蓋滿之前底下維持配對等待畫面
  String? _bossCovered;

  /// 隱藏電腦開場結束時，頭像、名字、段位各自落到頁面上的位置
  final _spots = {for (final k in _Spot.values) k: GlobalKey()};

  bool _bossPlaying(BattleState s) =>
      s.boss != null &&
      s.opponent != null &&
      s.round == 1 &&
      s.last == null &&
      _bossDone != s.id;

  Rect? _spotRect(_Spot k) {
    final box = _spots[k]!.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  /// 最近一次已經震動過的答案（iOS 的 sensoryFeedback 只在答案變動時響一次）
  int? _hapticN;

  void _answerHaptic() {
    final l = _m.state?.last;
    if (l == null || l.n == _hapticN) return;
    _hapticN = l.n;
    if (l.pick == l.answer) {
      Feedback2.success();
    } else {
      Feedback2.error();
    }
  }

  @override
  void initState() {
    super.initState();
    _hapticN = _m.state?.last?.n;
    _tick = Timer.periodic(const Duration(milliseconds: 100), (_) {
      _answerHaptic();
      setState(() {});
    });
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  BattleModel get _m => widget.model;

  /// 這回合結束後，答案留到下一題開始（最後一題則留到結果頁）
  BattleQuestion? _revealed(BattleState s, double now) {
    final l = s.last;
    if (l == null || !(s.status == 'finished' || now < (s.starts ?? 0))) {
      return null;
    }
    for (final q in [_m.current, _m.previous]) {
      if (q?.n == l.n) return q;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = _m.state;
    if (s == null) return const SizedBox.shrink();
    final now = _m.serverNow;
    final shown = _revealed(s, now);
    final q = _m.current;
    final starts = s.starts, ends = s.ends;
    final live =
        shown == null &&
        q != null &&
        q.n == s.round &&
        starts != null &&
        ends != null &&
        now >= starts;
    final n = shown?.n ?? s.round;

    final List<Widget> body;
    if (shown != null) {
      final l = s.last!;
      body = [
        _bar(p, null, s),
        Expanded(child: _question(p, s, shown, l)),
        _PopIn(
          key: ValueKey('points${l.n}'),
          child: Text(
            l.points > 0 ? '+${l.points}' : (l.pick == null ? '時間到' : '答錯'),
            style: ts(
              F.title2,
              w: w7,
              c: l.points > 0 ? p.hsnuSky : p.hsnuMagenta,
            ),
          ),
        ),
        Text('對手 +${l.opponentPoints}', style: ts(F.sub, c: p.sec)),
      ];
    } else if (live) {
      final timeUp = now >= ends;
      body = [
        _bar(p, ends, s),
        Expanded(child: _question(p, s, q, null)),
        Text(
          timeUp ? '時間到' : (_m.picks.containsKey(q.n) ? '等待對手作答' : ' '),
          style: ts(F.sub, c: p.sec),
        ),
      ];
    } else {
      final left = (((starts ?? now) - now) / 1000).ceil().clamp(1, 9);
      body = [
        const Spacer(),
        if (s.round == 1 && s.last == null)
          _Intro(
            you: s.you,
            opponent: s.opponent,
            avatarKey: _spots[_Spot.avatar],
            hideAvatar: _bossPlaying(s),
          ),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          switchInCurve: Curves.easeOutBack,
          transitionBuilder: (child, a) =>
              MediaQuery.disableAnimationsOf(context)
              ? FadeTransition(opacity: a, child: child)
              : FadeTransition(
                  opacity: a,
                  child: ScaleTransition(
                    scale: Tween(begin: 1.8, end: 1.0).animate(a),
                    child: child,
                  ),
                ),
          child: Text(
            '$left',
            key: ValueKey(left),
            style: ts(72, w: w7, c: p.ink),
          ),
        ),
        Text(
          s.round == 1 ? '準備開始' : '下一題',
          style: ts(F.headline, w: w6, c: p.sec),
        ),
        if (s.round == 1 && s.last == null && s.note != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              s.note!,
              textAlign: TextAlign.center,
              style: ts(F.sub, w: w6, c: p.accent),
            ),
          ),
        const Spacer(),
      ];
    }

    return Stack(
      children: [
        if (_bossPlaying(s) && _bossCovered != s.id)
          _Searching(model: _m)
        else
          _page(p, s, n, body),
        if (_bossPlaying(s))
          Positioned.fill(
            // 開場色塊每一格都在動，自己一層，不會連帶底下的頁面一起重畫
            child: RepaintBoundary(
              child: _BossTakeover(
                key: ValueKey(s.id),
                boss: s.opponent!,
                line: s.boss!,
                late: (s.starts ?? 0) - now < 5000,
                target: _spotRect,
                onCovered: () => setState(() => _bossCovered = s.id),
                onDone: () => setState(() => _bossDone = s.id),
              ),
            ),
          ),
      ],
    );
  }

  Widget _page(Palette p, BattleState s, int n, List<Widget> body) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
        child: Column(
          children: [
            Row(
              children: [
                CircleBtn(
                  icon: SFIcons.xmark,
                  size: 44,
                  label: '離開對戰',
                  onTap: widget.onLeave,
                ),
                Expanded(
                  child: Text(
                    '第 $n / ${s.rounds} 題',
                    textAlign: TextAlign.center,
                    style: ts(F.headline, w: w6, c: p.ink),
                  ),
                ),
                const SizedBox(width: 44),
              ],
            ),
            const SizedBox(height: 12),
            _scoreboard(p, s),
            const SizedBox(height: 14),
            ...body,
          ],
        ),
      ),
    );
  }

  Widget _bar(Palette p, double? ends, BattleState s) => _TimeBar(
    palette: p,
    ends: ends,
    now: () => _m.serverNow,
    length: s.roundMs.toDouble(),
  );

  Widget _scoreboard(Palette p, BattleState s) {
    final o = s.opponent;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: inkDecoration(p, radius: Radii.section),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _side(p, s.you, false, false)),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
            child: Text(
              'VS',
              style: ts(F.cap, w: w7, c: p.ter),
            ),
          ),
          Expanded(
            child: o == null
                ? const SizedBox.shrink()
                : _side(
                    p,
                    o,
                    true,
                    s.opponentAnswered && s.last?.n != s.round,
                    landing: _bossPlaying(s),
                  ),
          ),
        ],
      ),
    );
  }

  /// landing：隱藏電腦的名字和段位還在飛過來，先藏著（對手那邊也標出位置給開場動畫）
  Widget _side(
    Palette p,
    BattleSide x,
    bool end,
    bool done, {
    bool landing = false,
  }) => Column(
    crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
    children: [
      Opacity(
        key: end ? _spots[_Spot.name] : null,
        opacity: landing ? 0 : 1,
        child: Text(
          x.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: ts(F.cap, w: w6, c: p.ink),
        ),
      ),
      TweenAnimationBuilder<double>(
        tween: Tween(end: x.score.toDouble()),
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => Text(
          '${v.round()}',
          style: ts(30, w: w7, c: p.ink, h: 1.2),
        ),
      ),
      Opacity(
        key: end ? _spots[_Spot.tier] : null,
        opacity: landing ? 0 : 1,
        child: Text(
          done ? '已作答' : '${x.tierText}・${x.rating}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: ts(F.cap, c: done ? p.accent : p.sec),
        ),
      ),
    ],
  );

  Widget _question(
    Palette p,
    BattleState s,
    BattleQuestion q,
    BattleLast? last,
  ) {
    final mine = last != null ? last.pick : _m.picks[q.n];
    final canTap = last == null && mine == null && q.n == s.round;
    return LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: c.maxHeight),
          child: Column(
            children: [
              StaggerIn(
                key: ValueKey('prompt${q.n}'),
                index: 0,
                child: Container(
                  // 題目固定在上方 110 高的區塊正中間，選項位置每題都一樣（同 iOS）
                  constraints: const BoxConstraints(minHeight: 110),
                  margin: const EdgeInsets.only(top: 14, bottom: 10),
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          q.prompt,
                          maxLines: 1,
                          style: ts(q.toZh ? 40 : 32, w: w7, c: p.ink),
                        ),
                      ),
                      if (q.pos.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          q.pos,
                          semanticsLabel: '詞性 ${q.pos}',
                          style: ts(F.sub, w: w6, c: p.sec),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              for (final (i, o) in q.options.indexed)
                StaggerIn(
                  key: ValueKey('option${q.n}-$i'),
                  index: i + 1,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: AnswerOption(
                      letter: String.fromCharCode(65 + i),
                      text: o,
                      state: last != null
                          ? (i == last.answer
                                ? AnswerState.right
                                : (i == mine
                                      ? AnswerState.wrong
                                      : AnswerState.used))
                          : (mine == null || i == mine
                                ? AnswerState.idle
                                : AnswerState.used),
                      onTap: canTap ? () => _m.answer(i) : null,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Result extends StatefulWidget {
  const _Result({required this.model});
  final BattleModel model;
  @override
  State<_Result> createState() => _ResultState();
}

class _ResultState extends State<_Result> {
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    // iOS：結果頁出現時震動一次（獲勝和其他結果不同）
    final r = widget.model.state?.result;
    if (r == null) return;
    if (r.outcome == 'win') {
      Feedback2.success();
    } else {
      Feedback2.error();
    }
  }

  List<Word> _saveMissed(List<BattleWord> missed) {
    final words = [
      for (final w in missed)
        if (Dict.lookup(w.term) case final e?)
          if (AppStore.shared.add(e) case final x?) x,
    ];
    setState(() => _saved = true);
    return words;
  }

  static String _signed(int v) => v > 0 ? '+$v' : (v < 0 ? '−${-v}' : '0');

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = widget.model.state;
    final r = s?.result;
    if (s == null || r == null) return const SizedBox.shrink();
    // 列與列之間的細線（同 SectionBox）
    final line = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(height: .5, color: p.separator),
    );
    final missed = r.words.where((w) => !w.right).toList();
    final title = r.reason == 'abandoned'
        ? '對戰中斷'
        : switch (r.outcome) {
            'win' => '獲勝',
            'loss' => '落敗',
            _ => '平手',
          };
    final rating = s.rated
        ? '積分 ${s.you.rating}（${_signed(r.delta)}）・${s.you.tierText}'
        : (s.note ?? '本場不計分');
    final o = s.opponent;
    return SafeArea(
      child: Column(
        children: [
          Expanded(
            child: BottomFade(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: 20,
                      horizontal: 16,
                    ),
                    decoration: inkDecoration(p, radius: Radii.section),
                    child: Column(
                      children: [
                        _PopIn(
                          child: Column(
                            children: [
                              if (r.outcome == 'win' && r.reason != 'abandoned')
                                Icon(
                                  SFIcons.trophyFill,
                                  size: 40,
                                  color: p.accent,
                                ),
                              Text(
                                title,
                                style: ts(36, w: w7, c: p.ink),
                              ),
                            ],
                          ),
                        ),
                        if (r.reason == 'left')
                          Text(
                            r.outcome == 'win' ? '對手已離開' : '您已離開本場對戰',
                            style: ts(F.sub, c: p.sec),
                          ),
                        const SizedBox(height: 6),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${s.you.score}',
                                style: ts(40, w: w7, c: p.accent),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: Text(':', style: ts(F.title2, c: p.ter)),
                              ),
                              Text(
                                '${s.opponent?.score ?? 0}',
                                style: ts(40, w: w7, c: p.ink),
                              ),
                            ],
                          ),
                        ),
                        if (o != null)
                          PlayerMenu(
                            model: widget.model,
                            pid: o.pid,
                            name: o.name,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(o.name, style: ts(F.cap, c: p.sec)),
                                  if (o.pid != null) ...[
                                    const SizedBox(width: 4),
                                    Icon(
                                      SFIcons.ellipsisCircle,
                                      size: 14,
                                      color: p.sec,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        const SizedBox(height: 6),
                        Text(
                          rating,
                          style: ts(F.sub, w: w6, c: p.ink),
                        ),
                      ],
                    ),
                  ),
                  if (s.rated && r.breakdown.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
                      child: Text(
                        '本局積分',
                        style: ts(F.sub, w: w6, c: p.sec),
                      ),
                    ),
                    Container(
                      decoration: inkDecoration(p, radius: Radii.section),
                      child: Column(
                        children: [
                          for (final (label, v) in r.breakdown) ...[
                            RowTile(title: label, value: _signed(v)),
                            line,
                          ],
                          RowTile(
                            titleWidget: Text(
                              '合計',
                              style: ts(F.body, w: w7, c: p.ink),
                            ),
                            trailing: Text(
                              _signed(r.delta),
                              style: ts(F.body, w: w7, c: p.sec),
                            ),
                          ),
                          line,
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                            child: _TierProgress(
                              rating: s.you.rating,
                              from: r.tierFrom,
                              next: r.tierNext,
                              nextName: r.nextName,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (r.words.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
                      child: Text(
                        '本場單字',
                        style: ts(F.sub, w: w6, c: p.sec),
                      ),
                    ),
                    Container(
                      decoration: inkDecoration(p, radius: Radii.section),
                      child: Column(
                        children: [
                          // 點一個字看詳情（同查詢的確認單字頁，可直接加入）
                          for (final (i, w) in r.words.indexed) ...[
                            if (i > 0) line,
                            KeyedSubtree(
                              child: RowTile(
                                onTap: () =>
                                    unawaited(showWordConfirm(context, w.term)),
                                leading: Icon(
                                  w.right
                                      ? SFIcons.checkmarkCircleFill
                                      : SFIcons.xmarkCircleFill,
                                  size: 20,
                                  color: w.right ? p.hsnuSky : p.hsnuMagenta,
                                  semanticLabel: w.right ? '答對' : '答錯',
                                ),
                                titleWidget: Text(
                                  w.term,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: ts(F.headline, w: w6, c: p.ink),
                                ),
                                value: w.zh,
                                chevron: true,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Column(
              children: [
                if (missed.isNotEmpty) ...[
                  Row(
                    children: [
                      Expanded(
                        child: PillButton(
                          label: '僅練習答錯的單字',
                          width: double.infinity,
                          onTap: () {
                            // 先加進我的單字，練習的進度才會留下來
                            final words = _saveMissed(missed);
                            if (words.isNotEmpty) {
                              unawaited(startStudy(context, '答錯的字', words));
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: PillButton(
                          label: _saved ? '已加入單字' : '加入我的單字',
                          width: double.infinity,
                          onTap: _saved ? null : () => _saveMissed(missed),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
                if (r.canRematch) ...[
                  if (r.rematch == 'theirs') ...[
                    Text(
                      '朋友想再來一場',
                      style: ts(F.sub, w: w6, c: p.accent),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: PillButton(
                          label: '完成',
                          width: double.infinity,
                          onTap: () => unawaited(widget.model.leave()),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: PrimaryButton(
                          label: '再來一場',
                          width: double.infinity,
                          onTap: () => unawaited(widget.model.rematch()),
                        ),
                      ),
                    ],
                  ),
                ] else
                  PrimaryButton(
                    label: '完成',
                    width: double.infinity,
                    onTap: () => unawaited(widget.model.leave()),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// MARK: 動畫

/// 第一題前，兩邊玩家從左右滑進來，中間是 VS
class _Intro extends StatefulWidget {
  const _Intro({
    required this.you,
    required this.opponent,
    this.avatarKey,
    this.hideAvatar = false,
  });
  final BattleSide you;
  final BattleSide? opponent;

  /// 對手頭像的位置（隱藏電腦開場的頭像落在這裡）；還在飛過來時先藏著
  final GlobalKey? avatarKey;
  final bool hideAvatar;
  @override
  State<_Intro> createState() => _IntroState();
}

class _IntroState extends State<_Intro> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..forward();

  @override
  void initState() {
    super.initState();
    if (AppSettings.shared.haptics) unawaited(HapticFeedback.heavyImpact());
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final still = MediaQuery.disableAnimationsOf(context);
    final a = CurvedAnimation(parent: _c, curve: Curves.easeOutBack);
    Widget card(BattleSide x, bool mine) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: inkDecoration(p, radius: Radii.section),
        child: Column(
          children: [
            Opacity(
              key: mine ? null : widget.avatarKey,
              opacity: !mine && widget.hideAvatar ? 0 : 1,
              child: Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: mine ? p.accent : p.sec.withValues(alpha: .35),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  x.name.isEmpty ? '?' : x.name.characters.first,
                  style: ts(24, w: w7, c: mine ? p.onAccent : p.ink),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              x.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ts(F.sub, w: w6, c: p.ink),
            ),
            Text(
              '${x.tierText}・${x.rating}',
              maxLines: 1,
              style: ts(F.cap, c: p.sec),
            ),
          ],
        ),
      ),
    );
    final o = widget.opponent;
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: AnimatedBuilder(
        animation: a,
        builder: (_, _) {
          final v = still ? 1.0 : a.value;
          return Row(
            children: [
              Expanded(
                child: Transform.translate(
                  offset: Offset(-260 * (1 - v), 0),
                  child: Row(children: [card(widget.you, true)]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Opacity(
                  opacity: still ? 1 : _c.value,
                  child: Transform.scale(
                    scale: .2 + .8 * v,
                    child: Text(
                      'VS',
                      style: ts(28, w: FontWeight.w900, c: p.accent),
                    ),
                  ),
                ),
              ),
              if (o != null)
                Expanded(
                  child: Transform.translate(
                    offset: Offset(260 * (1 - v), 0),
                    child: Row(children: [card(o, false)]),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// 隱藏電腦開場交棒給頁面的三個位置：倒數畫面對手卡片的頭像，上方記分卡的名字和段位
enum _Spot { avatar, name, tier }

/// 隱藏電腦的開場，用 App 自己的顏色：主色的色塊帶著波浪邊緣從下往上流過整個畫面（前面有一層淡的），
/// 對手卡片一塊一塊升上來，台詞用膠囊跳出來。接著色塊繼續往上流走，頭像、名字、段位同時滑到
/// 頁面上各自的位置（target），開場就接在倒數畫面上結束
class _BossTakeover extends StatefulWidget {
  const _BossTakeover({
    super.key,
    required this.boss,
    required this.line,
    required this.late,
    required this.target,
    required this.onCovered,
    required this.onDone,
  });
  final BattleSide boss;
  final String line;

  /// 進來時離開始不到五秒（例如重新連上），就不播
  final bool late;
  final Rect? Function(_Spot) target;

  /// 色塊蓋滿整個畫面了
  final VoidCallback onCovered;
  final VoidCallback onDone;
  @override
  State<_BossTakeover> createState() => _BossTakeoverState();
}

class _BossTakeoverState extends State<_BossTakeover>
    with SingleTickerProviderStateMixin {
  static const _flowIn = .7,
      _partsAt = .5,
      _chipAt = 1.25,
      _outAt = 2.9,
      _flowOut = .8,
      _glide = .85;
  static const _total = _outAt + _glide;
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (_total * 1000).round()),
  );
  final _rests = {for (final k in _Spot.values) k: GlobalKey()};

  /// 三塊在卡片裡的位置（全螢幕座標）
  final _restRects = <_Spot, Rect>{};

  /// 滑行開始那一刻定下的起點和終點（全螢幕座標）
  Map<_Spot, (Rect, Rect)>? _paths;
  bool _buzzed = false, _covered = false;

  double get _t => _c.value * _total;

  /// 只在開場剛出現時判斷一次（播的過程中剩下的時間一直在變少）
  late final bool _late = widget.late;

  @override
  void initState() {
    super.initState();
    if (_late) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onCovered();
        widget.onDone();
      });
      return;
    }
    _c.addListener(() {
      if (!_covered && _t >= _flowIn) {
        _covered = true;
        widget.onCovered();
      }
      if (!_buzzed && _t >= _chipAt) {
        _buzzed = true;
        if (AppSettings.shared.haptics) {
          unawaited(HapticFeedback.mediumImpact());
        }
      }
      if (_paths == null && _t >= _outAt) _measure();
    });
    _c.forward().whenComplete(() {
      if (mounted) widget.onDone();
    });
  }

  void _recordRests() {
    if (!mounted) return;
    for (final k in _Spot.values) {
      final box = _rests[k]!.currentContext?.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize && box.attached) {
        _restRects[k] = box.localToGlobal(Offset.zero) & box.size;
      }
    }
  }

  void _measure() {
    final paths = <_Spot, (Rect, Rect)>{};
    for (final k in _Spot.values) {
      final from = _restRects[k], to = widget.target(k);
      if (from != null && to != null && from.height > 0) paths[k] = (from, to);
    }
    _paths = paths;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  static double _clamp(double x) => x.clamp(0.0, 1.0);
  static double _smooth(double x) {
    final v = _clamp(x);
    return v < .5 ? 4 * v * v * v : 1 - math.pow(-2 * v + 2, 3) / 2;
  }

  static double _lerp(double a, double b, double p) => a + (b - a) * p;

  /// 卡片第 i 塊升到定位的進度：一塊接一塊，間隔 0.09 秒
  double _part(double t, int i) => _smooth((t - _partsAt - .09 * i) / .5);

  Widget _rise(double p, Widget child) => Opacity(
    opacity: p,
    child: Transform.translate(offset: Offset(0, 26 * (1 - p)), child: child),
  );

  // 會滑行的三塊。p 從 0（在卡片裡）到 1（落到頁面上），顏色一路從色塊上的換成頁面上的
  Widget _avatar(Palette p, double k) => Container(
    width: 112,
    height: 112,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: Color.lerp(p.onAccent, p.sec.withValues(alpha: .35), k),
      shape: BoxShape.circle,
    ),
    child: Text(
      widget.boss.name.isEmpty ? '?' : widget.boss.name.characters.first,
      style: ts(50, w: w7, c: Color.lerp(p.accent, p.ink, k)),
    ),
  );

  Widget _name(Palette p, double k) => Text(
    widget.boss.name,
    style: ts(44, w: w7, c: Color.lerp(p.onAccent, p.ink, k)),
  );

  Widget _tier(Palette p, double k) => Text(
    '${widget.boss.tierText}・${widget.boss.rating}',
    style: ts(
      F.headline,
      w: w6,
      c: Color.lerp(p.onAccent.withValues(alpha: .8), p.sec, k),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_late) return const SizedBox.shrink();
    final p = Palette.of(context);
    final still = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, box) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _t, h = box.maxHeight;
          final pin = _smooth(t / _flowIn),
              pout = _smooth((t - _outAt) / _flowOut),
              glide = _smooth((t - _outAt) / _glide);
          final gliding = t >= _outAt;
          final wave = still
              ? 0.0
              : math.sin(math.pi * pin) + math.sin(math.pi * pout);
          // 進場時色塊的上緣往上掃，出場時換下緣往上掃
          final front = _FlowSheet(
            top: _lerp(h + 60, -80, pin),
            bottom: _lerp(h + 60, -80, pout),
            wave: 34 * wave,
            phase: t * 5,
          );
          final back = _FlowSheet(
            top: _lerp(h + 60, -80, _smooth((t + .12) / _flowIn)),
            bottom: _lerp(h + 60, -80, _smooth((t - _outAt - .14) / _flowOut)),
            wave: 46 * wave,
            phase: t * 4 + 1.7,
          );
          final ring = _clamp((t - _partsAt - .15) / .9);
          final chip = _clamp((t - _chipAt) / .45);
          final pop = 1 - math.exp(-6 * chip) * math.cos(9 * chip);
          Widget rest(_Spot k, Widget child) =>
              Opacity(key: _rests[k], opacity: gliding ? 0 : 1, child: child);
          // 卡片還在原位時，每一格記下三塊的位置，滑行就從最後記到的地方出發
          if (!gliding) {
            WidgetsBinding.instance.addPostFrameCallback((_) => _recordRests());
          }
          final card = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _rise(
                _part(t, 0) * (1 - pout),
                Text(
                  '隱藏對手',
                  style: ts(
                    F.foot,
                    w: w6,
                    c: p.onAccent.withValues(alpha: .75),
                  ).copyWith(letterSpacing: 6),
                ),
              ),
              const SizedBox(height: 32),
              _rise(
                _part(t, 1),
                Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    Transform.scale(
                      scale: 1 + .8 * ring,
                      child: Container(
                        width: 112,
                        height: 112,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: p.onAccent.withValues(
                              alpha: .5 * (1 - ring),
                            ),
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                    rest(_Spot.avatar, _avatar(p, 0)),
                  ],
                ),
              ),
              const SizedBox(height: 26),
              _rise(_part(t, 2), rest(_Spot.name, _name(p, 0))),
              const SizedBox(height: 10),
              _rise(_part(t, 3), rest(_Spot.tier, _tier(p, 0))),
              const SizedBox(height: 52),
              Opacity(
                opacity: _clamp((t - _chipAt) / .15) * (1 - pout),
                child: Transform.scale(
                  scale: still ? 1 : .6 + .4 * pop,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 26,
                      vertical: 14,
                    ),
                    decoration: inkDecoration(
                      p,
                      fill: Color.alphaBlend(p.onAccent, p.card),
                      radius: 999,
                    ),
                    child: Text(
                      '「${widget.line}」',
                      style: ts(F.title3, w: w7, c: p.accent),
                    ),
                  ),
                ),
              ),
            ],
          );
          final me = context.findRenderObject() as RenderBox?;
          final origin = me != null && me.hasSize
              ? me.localToGlobal(Offset.zero)
              : Offset.zero;
          Widget fly(_Spot k, Widget child) {
            final path = _paths?[k];
            if (path == null) return const SizedBox.shrink();
            final (from, to) = path;
            final scale = _lerp(1, to.height / from.height, glide);
            final c = Offset.lerp(from.center, to.center, glide)! - origin;
            return Positioned(
              left: c.dx - from.width / 2,
              top: c.dy - from.height / 2,
              width: from.width,
              height: from.height,
              child: Transform.scale(
                scale: scale,
                child: OverflowBox(maxWidth: double.infinity, child: child),
              ),
            );
          }

          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _FlowPainter(back, p.accent.withValues(alpha: .4)),
                ),
              ),
              Positioned.fill(
                child: CustomPaint(painter: _FlowPainter(front, p.accent)),
              ),
              Positioned.fill(
                child: ClipPath(
                  clipper: _FlowClipper(front),
                  child: Center(child: card),
                ),
              ),
              if (gliding) ...[
                fly(_Spot.avatar, _avatar(p, glide)),
                fly(_Spot.name, _name(p, glide)),
                fly(_Spot.tier, _tier(p, glide)),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// 整個寬度上，夾在兩條波浪邊緣中間的帶狀色塊
class _FlowSheet {
  _FlowSheet({
    required this.top,
    required this.bottom,
    required this.wave,
    required this.phase,
  });
  final double top, bottom, wave, phase;

  Size? _size;
  Path? _path;

  /// 同一格裡色塊和裁切用同一條波浪，算一次就好
  Path path(Size size) {
    if (_path != null && _size == size) return _path!;
    _size = size;
    return _path = _build(size);
  }

  Path _build(Size size) {
    double y(double base, double x, double shift) {
      final u = x / math.max(1, size.width) * 2 * math.pi;
      return base +
          wave *
              (math.sin(u * 1.2 + phase + shift) * .65 +
                  math.sin(u * 2.6 - phase * 1.3 + shift) * .35);
    }

    final xs = [for (var x = 0.0; x < size.width; x += 6) x, size.width];
    final p = Path()..moveTo(0, y(top, 0, 0));
    for (final x in xs) {
      p.lineTo(x, y(top, x, 0));
    }
    for (final x in xs.reversed) {
      p.lineTo(x, math.max(y(top, x, 0), y(bottom, x, 2.1)));
    }
    return p..close();
  }
}

class _FlowPainter extends CustomPainter {
  _FlowPainter(this.sheet, this.color);
  final _FlowSheet sheet;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawPath(sheet.path(size), Paint()..color = color);
  @override
  bool shouldRepaint(_FlowPainter old) => true;
}

class _FlowClipper extends CustomClipper<Path> {
  _FlowClipper(this.sheet);
  final _FlowSheet sheet;
  @override
  Path getClip(Size size) => sheet.path(size);
  @override
  bool shouldReclip(_FlowClipper old) => true;
}

/// 彈一下出現
class _PopIn extends StatefulWidget {
  const _PopIn({super.key, required this.child});
  final Widget child;
  @override
  State<_PopIn> createState() => _PopInState();
}

class _PopInState extends State<_PopIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final a = CurvedAnimation(parent: _c, curve: Curves.elasticOut);
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) => Opacity(
        opacity: _c.value.clamp(0, 1),
        child: Transform.scale(
          scale: still ? 1 : .4 + .6 * a.value,
          child: child,
        ),
      ),
      child: widget.child,
    );
  }
}

// MARK: 段位、檢舉和賽季排行

/// 目前在這個段位走到哪裡，離下一段還差幾分
class _TierProgress extends StatelessWidget {
  const _TierProgress({
    required this.rating,
    this.from,
    this.next,
    this.nextName,
  });
  final int rating;
  final int? from, next;
  final String? nextName;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final f = from, n = next;
    if (f == null) return const SizedBox.shrink();
    if (n == null || n <= f) return Text('已達最高段位', style: ts(F.cap, c: p.sec));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipPath(
          clipper: ShapeBorderClipper(shape: SquircleBorder(radius: 4)),
          child: LinearProgressIndicator(
            value: ((rating - f) / (n - f)).clamp(0.0, 1.0),
            minHeight: 4,
            backgroundColor: p.fill,
            color: p.accent,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '離${nextName ?? '下一段'}還差 ${math.max(0, n - rating)} 分',
          style: ts(F.cap, c: p.sec),
        ),
      ],
    );
  }
}

/// 長按暱稱：檢舉暱稱（四種原因，送出後再問要不要封鎖）或封鎖這位玩家
class PlayerMenu extends StatelessWidget {
  const PlayerMenu({
    super.key,
    required this.model,
    required this.pid,
    required this.name,
    required this.child,
  });
  final BattleModel model;
  final String? pid;
  final String name;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final id = pid;
    if (id == null || id == model.me?.pid) return child;
    return Tap(
      // iOS 是長按才跳出選單，點一下不做事
      onLongPress: () => _menu(context, id),
      dim: false,
      child: child,
    );
  }

  void _menu(BuildContext context, String id) => chooseAction(
    context,
    name,
    actions: [
      AlertAction('檢舉暱稱', onTap: () => _report(context, id)),
      AlertAction(
        '封鎖此玩家',
        destructive: true,
        onTap: () => unawaited(_block(context, id)),
      ),
    ],
  );

  void _report(BuildContext context, String id) => chooseAction(
    context,
    '檢舉「$name」此暱稱',
    actions: [
      for (final (code, label) in BattleModel.reportReasons)
        AlertAction(
          label,
          onTap: () async {
            final e = await model.report(id, code);
            if (!context.mounted) return;
            if (e != null) {
              unawaited(showAlert(context, e));
              return;
            }
            unawaited(
              showAlert(
                context,
                '感謝回報，我們將儘速處理',
                message: '是否一併封鎖此玩家？',
                actions: [
                  AlertAction(
                    '一併封鎖',
                    destructive: true,
                    onTap: () => unawaited(_block(context, id)),
                  ),
                  const AlertAction('不用'),
                ],
              ),
            );
          },
        ),
    ],
  );

  Future<void> _block(BuildContext context, String id) async {
    final e = await model.block(id);
    if (!context.mounted) return;
    // iOS：成功時整句當作提示的標題，只有一個「好」
    unawaited(showAlert(context, e ?? '已封鎖。之後不會再與對方配對，排行榜上亦會顯示為匿名玩家。'));
  }
}

/// 上賽季前 20 名和本賽季的預估排名
/// 離賽季最後一天 30 天以內（台北時間）。和 iPhone 版 TierDetail.resetSoon 相同
bool seasonResetSoon(DateTime? end, DateTime now) {
  if (end == null) return false;
  final t = now.toUtc().add(const Duration(hours: 8));
  return DateTime.utc(
        end.year,
        end.month,
        end.day,
      ).difference(DateTime.utc(t.year, t.month, t.day)).inDays <=
      30;
}

/// 段位詳細：自己的勝率和名次百分比、這個賽季的分數分布、各段位的人數和平均勝率。
/// 點單字對戰首頁戰績卡上的段位名稱打開。和 iPhone 版 TierDetailView 相同。
class TierDetailPage extends StatefulWidget {
  const TierDetailPage({super.key, required this.model});
  final BattleModel model;
  @override
  State<TierDetailPage> createState() => _TierDetailPageState();
}

class _TierDetailPageState extends State<TierDetailPage> {
  Map<String, dynamic>? _d;
  String? _failed;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _failed = null);
    try {
      final d = await widget.model.tierDetail();
      if (mounted) setState(() => _d = d);
    } catch (e) {
      if (mounted) setState(() => _failed = BattleModel._clean(e));
    }
  }

  static String _pct(Object? v) =>
      v == null ? '—' : '${((v as num) * 100).toStringAsFixed(1)}%';

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final d = _d;
    if (d == null) {
      return NavPage(
        title: '段位',
        large: true,
        slivers: [
          Sec(
            children: [
              if (_failed != null)
                RowTile(
                  title: '無法讀取段位資料，請再試一次',
                  subtitle: _failed,
                  titleColor: p.accent,
                  onTap: () => unawaited(_load()),
                )
              else
                const SizedBox(
                  height: 96,
                  child: Center(child: CircularProgressIndicator()),
                ),
            ],
          ),
        ],
      );
    }
    final tiers = [
      for (final t in d['tiers'] as List? ?? const [])
        t as Map<String, dynamic>,
    ];
    final me = d['me'] as Map<String, dynamic>?;
    final rating = me?['rating'] as int? ?? widget.model.me?.rating;
    int tierOf(int r) =>
        tiers.lastIndexWhere((t) => r >= (t['from'] as int)) + 1;
    final myTier = rating == null ? null : tierOf(rating);
    final mine = myTier == null || myTier < 1 ? null : tiers[myTier - 1];
    final total = d['players'] as int? ?? 0;
    final end = DateTime.tryParse('${d['season_end'] ?? ''}');
    return NavPage(
      title: '段位',
      large: true,
      slivers: [
        Sec(
          header: '${d['season'] ?? ''} 我的段位'.trim(),
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              // iOS：段位和積分在上面一行，勝率、贏過玩家、下賽季分數接在下面、整行寬
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (myTier != null && myTier >= 1) ...[
                        TierBadge(myTier, size: 38, framed: true),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              mine?['name'] as String? ??
                                  widget.model.me?.tierText ??
                                  '',
                              style: ts(F.title2, w: w7, c: p.accent),
                            ),
                            if (rating != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                '$rating 分',
                                style: ts(F.headline, w: w6, c: p.ink),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (me != null) ...[
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _stat(p, '我的勝率', _pct(me['win_rate']))),
                        Expanded(
                          child: _stat(p, '贏過玩家', _pct(me['percentile'])),
                        ),
                      ],
                    ),
                  ],
                  if (mine?['reset'] case final int reset) ...[
                    const SizedBox(height: 10),
                    Text('下賽季從 $reset 分開始', style: ts(F.sub, c: p.sec)),
                  ],
                ],
              ),
            ),
          ],
        ),
        // 分數分布併在這裡：每個段位占全部玩家（含電腦）的比例。勝率在真人不夠多時是理論值，前面加「約」
        Sec(
          header: '各段位詳細資料',
          children: [
            for (final t in tiers)
              RowTile(
                leading: TierBadge(
                  t['index'] as int,
                  size: 24,
                  active: t['index'] == myTier,
                ),
                title: t['name'] as String,
                titleColor: t['index'] == myTier ? p.accent : null,
                // 分數範圍和占比放副標題，右邊只放勝率，窄螢幕才不會被截斷
                subtitle:
                    '${t['next'] == null ? '${t['from']} 分以上' : '${t['from']}–${(t['next'] as int) - 1} 分'}'
                    '・占 ${total == 0 ? '—' : _pct((t['players'] as int? ?? 0) / total)}',
                value:
                    '勝率 ${t['estimated'] == true ? '約 ' : ''}${_pct(t['win_rate'])}',
              ),
          ],
        ),
        // 重置分數：和伺服器的 battle_season_reset 同一條規則（依賽季最後的積分所在段位）。賽季剩一個月才顯示
        if (seasonResetSoon(end, ServerClock.now()))
          Sec(
            header: end == null ? '賽季重置' : '賽季重置 ${end.month}/${end.day}',
            children: [
              for (final t in tiers)
                if (t['reset'] != null)
                  RowTile(
                    title: t['name'] as String,
                    titleColor: t['index'] == myTier ? p.accent : null,
                    value: '${t['reset']} 分',
                  ),
            ],
          ),
      ],
    );
  }

  Widget _stat(Palette p, String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: ts(F.foot, c: p.sec)),
      const SizedBox(height: 2),
      Text(
        value,
        style: ts(28, w: w7, c: p.ink, h: 1.15),
      ),
    ],
  );
}

class BattleBoardPage extends StatefulWidget {
  const BattleBoardPage({super.key, required this.model});
  final BattleModel model;
  @override
  State<BattleBoardPage> createState() => _BattleBoardPageState();
}

class _BattleBoardPageState extends State<BattleBoardPage> {
  Map<String, dynamic>? _b;
  String? _failed;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final b = await widget.model.board();
      if (mounted) {
        setState(() {
          _b = b;
          _failed = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _failed = BattleModel._clean(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final b = _b;
    if (b == null) {
      return NavPage(
        title: '賽季排行',
        large: true,
        slivers: [
          Sec(
            children: [
              if (_failed != null)
                RowTile(
                  title: '無法讀取排行，請再試一次',
                  subtitle: _failed,
                  titleColor: p.accent,
                  onTap: () => unawaited(_load()),
                )
              else
                const SizedBox(
                  height: 96,
                  child: Center(child: CircularProgressIndicator()),
                ),
            ],
          ),
        ],
      );
    }
    final minGames = b['min_games'] as int? ?? 60;
    final liveMin = b['live_min_games'] as int? ?? 10;
    return NavPage(
      title: '賽季排行',
      large: true,
      slivers: [
        Sec(
          header: '${b['season']} 即時排名',
          footer: '長按暱稱可檢舉或封鎖。',
          children: _rows(
            p,
            b['current'] as Map<String, dynamic>?,
            liveMin,
            '尚無玩家完成 $liveMin 場排名賽',
          ),
        ),
        // 第一季（2026 S6）沒有上賽季，整個 section 不顯示；第二季起顯示上賽季的最終排名
        if (b['has_previous'] == true)
          Sec(
            header: '${b['previous']} 最終排名',
            children: _rows(
              p,
              b['last'] as Map<String, dynamic>?,
              minGames,
              '上賽季無玩家完成 $minGames 場',
            ),
          ),
      ],
    );
  }

  List<Widget> _rows(
    Palette p,
    Map<String, dynamic>? season,
    int min,
    String empty,
  ) {
    final top = [
      for (final r in (season?['top'] as List? ?? const []))
        r as Map<String, dynamic>,
    ];
    final me = season?['me'] as Map<String, dynamic>?;
    return [
      if (top.isEmpty) RowTile(title: empty, titleColor: p.sec),
      for (final r in top) _row(p, r, min: min),
      if (me != null && !top.any((r) => r['me'] == true))
        _row(p, me, mine: true, min: min),
    ];
  }

  Widget _row(
    Palette p,
    Map<String, dynamic> r, {
    bool mine = false,
    required int min,
  }) {
    final rank = r['rank'] as int?;
    final pid = mine ? null : r['pid'] as String?;
    final name = mine
        ? (widget.model.me?.name ?? '您')
        : (r['name'] as String? ?? '匿名玩家');
    final self = mine || r['me'] == true;
    final rate = ((r['win_rate'] as num) * 100).round();
    return PlayerMenu(
      model: widget.model,
      pid: pid,
      name: name,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            SizedBox(
              width: 30,
              child: Text(
                rank?.toString() ?? '–',
                style: ts(
                  F.headline,
                  w: w7,
                  c: rank != null && rank <= 3 ? p.accent : p.ink,
                ),
              ),
            ),
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: self ? p.accent : p.sec.withValues(alpha: .3),
                shape: BoxShape.circle,
              ),
              child: Text(
                pid == null && !self
                    ? '?'
                    : (name.isEmpty ? '?' : name.characters.first),
                style: ts(F.sub, w: w7, c: self ? p.onAccent : p.ink),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(F.sub, w: w6, c: p.ink),
                  ),
                  Text(
                    mine && rank == null
                        ? '場數不足 ${r['games'] ?? 0} / $min'
                        : '${r['tier_name']}・勝率 $rate%',
                    style: ts(F.cap, c: p.sec),
                  ),
                ],
              ),
            ),
            Text(
              '${r['rating']}',
              style: ts(F.headline, w: w7, c: p.ink),
            ),
          ],
        ),
      ),
    );
  }
}

/// 設定 › 排行榜與封鎖：不顯示在排行榜、已封鎖的玩家
class BattleSettingsPage extends StatefulWidget {
  const BattleSettingsPage({super.key});
  @override
  State<BattleSettingsPage> createState() => _BattleSettingsPageState();
}

class _BattleSettingsPageState extends State<BattleSettingsPage> {
  bool _hidden = false, _loaded = false;
  List<Map<String, dynamic>>? _blocked;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final level = BattleModel().level;
    try {
      final me = await Cloud.shared.rpc('battle_me', {
        'p_level': level,
      }, const Duration(seconds: 10)) as Map<String, dynamic>;
      final b = await Cloud.shared.rpc(
        'battle_blocked',
        const {},
        const Duration(seconds: 10),
      ) as List;
      if (!mounted) return;
      setState(() {
        _hidden = me['hidden'] as bool? ?? false;
        _loaded = true;
        _blocked = [for (final x in b) x as Map<String, dynamic>];
        _error = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = BattleModel._clean(e);
          _blocked ??= [];
        });
      }
    }
  }

  Future<void> _setHidden(bool v) async {
    setState(() => _hidden = v);
    try {
      await Cloud.shared.rpc('battle_set_hidden', {
        'p_hidden': v,
      }, const Duration(seconds: 10));
    } catch (e) {
      if (mounted) {
        // iOS：失敗只顯示原因，開關維持使用者剛剛按的狀態
        setState(() => _error = BattleModel._clean(e));
      }
    }
  }

  Future<void> _unblock(Map<String, dynamic> b) async {
    setState(() => _blocked?.remove(b));
    try {
      await Cloud.shared.rpc('battle_unblock', {
        'p_id': b['id'],
      }, const Duration(seconds: 10));
    } catch (e) {
      if (mounted) setState(() => _error = BattleModel._clean(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final blocked = _blocked;
    return NavPage(
      title: '排行榜與封鎖',
      large: true,
      slivers: [
        Sec(
          footer: '排行榜上會顯示為「匿名玩家」。',
          children: [
            SwitchRow(
              title: '不顯示在排行榜',
              value: _hidden,
              onChanged: _loaded ? (v) => unawaited(_setHidden(v)) : (_) {},
            ),
          ],
        ),
        Sec(
          header: '已封鎖的玩家',
          footer: _error,
          children: [
            if (blocked == null)
              const SizedBox(
                height: 64,
                child: Center(child: CircularProgressIndicator()),
              )
            else if (blocked.isEmpty)
              RowTile(title: '尚未封鎖任何玩家', titleColor: p.sec)
            else
              for (final b in blocked)
                RowTile(
                  title: b['name'] as String? ?? '玩家',
                  trailing: Tap(
                    onTap: () => unawaited(_unblock(b)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 8,
                      ),
                      child: Text(
                        '解除封鎖',
                        style: ts(F.sub, w: w6, c: p.accent),
                      ),
                    ),
                  ),
                ),
          ],
        ),
      ],
    );
  }
}
