// 離線單字對戰（照 ios/JuanGo/BattleLocal.swift）：連不上伺服器時，對手是電腦、題目來自內建字典，不計段位和排行。
import 'dart:math';

import 'dictionary.dart';

class LocalRound {
  LocalRound({
    required this.prompt,
    required this.zh,
    required this.pos,
    required this.toZh,
    required this.options,
    required this.answer,
    required this.bot,
    required this.botMs,
  });
  final String prompt, zh, pos;
  final bool toZh;
  final List<String> options;
  final int answer, bot;
  final double botMs;
}

class LocalBattle {
  /// 離線模式：連不上伺服器時玩家選的
  static bool offline = false;
  static const matchID = 'local-bot', code = 'K7Q3';
  static const roundMs = 10000.0;
  static final _rng = Random();

  static double get nowMs => DateTime.now().millisecondsSinceEpoch.toDouble();

  /// 離線的自己：不是登入帳號，沒有段位
  static Map<String, dynamic> me() => {
    'name': '您',
    'pid': 'offline-me',
    'rating': 1000,
    'tier': 1,
    'tier_name': '離線練習',
    'wins': 0,
    'losses': 0,
    'draws': 0,
    'open': false,
  };

  static Map<String, dynamic> side(bool bot, [int score = 0]) => bot
      ? {
          'name': '電腦',
          'pid': 'demo-bot',
          'rating': 1236,
          'tier': 3,
          'tier_name': '至尊星耀',
          'score': score,
        }
      : {...me(), 'score': score};

  static Map<String, dynamic> waiting({required bool withBot}) => {
    'id': matchID,
    'status': 'waiting',
    'rated': false,
    'code': code,
    'round': 0,
    'now': nowMs,
    'you': side(false),
    'opponent': withBot ? side(true) : null,
  };

  /// 從字典隨機抽題（電腦約七成答對）
  static List<LocalRound> makeRounds([int count = 10]) {
    String first(List<String> zh) => zh.isEmpty ? '' : zh.first;
    final pool = Dict.all
        .where(
          (e) =>
              e.zh.isNotEmpty && !e.w.contains(' ') && first(e.zh).length <= 8,
        )
        .toList();
    if (pool.length < 20) return const [];
    return [
      for (var i = 0; i < count; i++)
        () {
          final e = pool[_rng.nextInt(pool.length)];
          final toZh = _rng.nextBool();
          final same = pool.where((x) => x.w != e.w && x.pos == e.pos).toList();
          final base = same.length >= 3
              ? same
              : pool.where((x) => x.w != e.w).toList();
          base.shuffle(_rng);
          final others = base.take(3).toList();
          final answerText = toZh ? first(e.zh) : e.w;
          final options = [
            for (final o in others) toZh ? first(o.zh) : o.w,
            answerText,
          ]..shuffle(_rng);
          final answer = max(0, options.indexOf(answerText));
          final wrong = [
            for (var k = 0; k < 4; k++)
              if (k != answer) k,
          ];
          final bot = _rng.nextDouble() < .7
              ? answer
              : wrong[_rng.nextInt(wrong.length)];
          return LocalRound(
            prompt: toZh ? e.w : first(e.zh),
            zh: toZh ? first(e.zh) : e.w,
            pos: e.pos,
            toZh: toZh,
            options: options,
            answer: answer,
            bot: bot,
            botMs: 2200 + _rng.nextDouble() * 4300,
          );
        }(),
    ];
  }

  /// 答對 33 分，加上最多 67 分的速度分（跟伺服器的曲線接近）
  static int points(double ms) =>
      33 +
      (67 *
              (1 -
                  (max(ms - 1000, 0).clamp(0, roundMs - 1000)) /
                      (roundMs - 1000)))
          .round();

  /// 打完一整場，每個新狀態交給 [apply]。[pick] 是玩家到目前為止對某一題的答案（選項、花了多少毫秒）。
  /// [alive] 回傳 false 就中止（離開了）。
  static Future<void> play({
    required (int, double)? Function(int n) pick,
    required void Function(Map<String, dynamic> state) apply,
    required bool Function() alive,
  }) async {
    final rounds = makeRounds();
    if (rounds.isEmpty) return;
    var you = 0, bot = 0;
    Map<String, dynamic>? last;
    for (var i = 0; i < rounds.length; i++) {
      final r = rounds[i], n = i + 1;
      final starts = nowMs + (n == 1 ? 3500 : 2600);
      final s = <String, dynamic>{
        'id': matchID,
        'status': 'playing',
        'rated': false,
        'round': n,
        'now': nowMs,
        'you': side(false, you),
        'opponent': side(true, bot),
        'starts': starts,
        'ends': starts + roundMs,
        'opponent_answered': false,
        'last': last,
        'rounds': rounds.length,
        'round_ms': roundMs.toInt(),
      };
      apply(s);
      await Future<void>.delayed(
        Duration(milliseconds: max(0, starts - nowMs - 900).round()),
      );
      if (!alive()) return;
      s['question'] = {
        'n': n,
        'to_zh': r.toZh,
        'prompt': r.prompt,
        'options': r.options,
        'pos': r.pos,
      };
      s['now'] = nowMs;
      apply(s);
      while (pick(n) == null || nowMs < starts + r.botMs) {
        if (!alive()) return;
        if (nowMs >= starts + roundMs) break;
        if (s['opponent_answered'] == false && nowMs >= starts + r.botMs) {
          s['opponent_answered'] = true;
          s['now'] = nowMs;
          apply(s);
        }
        await Future<void>.delayed(const Duration(milliseconds: 80));
      }
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (!alive()) return;
      final mine = pick(n);
      final got = mine != null && mine.$1 == r.answer ? points(mine.$2) : 0;
      final theirs = r.bot == r.answer ? points(r.botMs) : 0;
      you += got;
      bot += theirs;
      last = {
        'n': n,
        'answer': r.answer,
        'term': r.toZh ? r.prompt : r.zh,
        'zh': r.toZh ? r.zh : r.prompt,
        'pick': mine?.$1,
        'points': got,
        'opponent_pick': r.bot,
        'opponent_points': theirs,
      };
      if (n < rounds.length) continue;
      s
        ..['status'] = 'finished'
        ..['question'] = null
        ..['now'] = nowMs
        ..['you'] = side(false, you)
        ..['opponent'] = side(true, bot)
        ..['last'] = last
        ..['result'] = {
          'outcome': you > bot
              ? 'win'
              : you < bot
              ? 'loss'
              : 'draw',
          'reason': 'score',
          'delta': 0,
          'words': [
            for (var j = 0; j < rounds.length; j++)
              {
                'term': rounds[j].toZh ? rounds[j].prompt : rounds[j].zh,
                'zh': rounds[j].toZh ? rounds[j].zh : rounds[j].prompt,
                'right': pick(j + 1)?.$1 == rounds[j].answer,
              },
          ],
        };
      apply(s);
    }
  }
}
