import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:juango/wordwar/ww_data.dart';
import 'package:juango/wordwar/ww_engine.dart';
import 'package:juango/wordwar/ww_run.dart';

void main() {
  final r = WWRules(jsonDecode(File('assets/wordwar_rules.json').readAsStringSync()));
  final c = jsonDecode(File('../tools/wordwar/cases.json').readAsStringSync());
  test('規則案例', () {
    for (final p in c['interest']) { expect(r.interest(p[0]), p[1]); }
    for (final p in c['streak']) { expect(r.streakGold(p[0]), p[1]); }
    for (final p in c['stars']) { expect(r.stars(p[0]), p[1]); }
  });
  test('戰鬥案例（與 Python／Swift 共用）', () {
    final g = WWRandom(1);
    for (final f in c['fights']) {
      final out = WWBattle.fight([for (final w in f['words']) WWUnit.word(WWWord.fromJson(w), f['star'])], WWBattle.foes(f['node'], 0.05), g,
          foeShield: (WWBattle.shields[f['node']] ?? 0) * WWBattle.scale, limit: WWBattle.timeLimit(f['node']), pick: false);
      expect([out.win, out.survivors], [f['win'], f['survivors']], reason: 'node ${f['node']}');
    }
  });
  test('整局亂打 300 次、存檔讀回', () {
    final words = [for (var i = 0; i < 200; i++) WWWord('word$i', ['n.', 'v.', 'adj.', 'adv.'][i % 4], i % 6 + 1)];
    final g = WWRandom(99);
    var wins = 0;
    for (var seed = 0; seed < 300; seed++) {
      final run = WordWarRun(r, 1, words, seed);
      run.setUp(seed % WWStage.all.length);
      run.choose(WWStrategy.allCases[seed % WWStrategy.allCases.length], r);
      run.deal(r);
      for (var n = 0; n < 13 && run.cleared == null; n++) {
        run.upgrade(r);
        for (final o in [...run.shelf]) {
          if (run.buy(o, r)) run.answer(o, g.nextInt(4) > 0, r);
        }
        run.buyItem(r);
        for (final t in [...run.recruited]) {
          if (run.bag.isNotEmpty) run.equip(run.bag.first, t, r);
        }
        if (run.box != null) run.take(run.box!.first);
        for (final t in [...run.recruited]) {
          if (run.zone(t) == 2) {
            for (var s = 0; s < run.capacity(0, r); s++) {
              if (run.occupant(0, s) == null) { run.place(t, 0, s, r); break; }
            }
          }
        }
        expect(run.benchFree(r) >= 0, true);
        if (seed % 7 == 0 && run.recruited.length > 2) run.sell(run.recruited[0], r);
        run.refresh(r);
        run.advance(r);
        expect(run.gold >= 0 && run.health >= 0, true);
      }
      expect(run.cleared != null, true);
      final back = WordWarRun.fromJson(jsonDecode(jsonEncode(run.toJson())));
      expect(back.gold, run.gold);
      if (run.cleared == true) wins++;
    }
    // ignore: avoid_print
    print('亂打通關 $wins/300');
  });
}
