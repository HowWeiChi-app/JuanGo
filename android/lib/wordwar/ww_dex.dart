// 單字圖鑑：只記遊戲裡的表現（答對、答錯、星級、用過的裝備），和正式熟練度分開
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ink.dart';
import '../dictionary.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import 'ww_data.dart';
import '../widgets.dart';

class WWRecord {
  int right = 0, wrong = 0, star = 0;
  Set<String> gear = {};
  WWRecord();
  WWRecord.fromJson(Map j)
    : right = j['right'] ?? 0,
      wrong = j['wrong'] ?? 0,
      star = j['star'] ?? 0,
      gear = Set<String>.from(j['gear'] ?? []);
  Map<String, dynamic> toJson() => {
    'right': right,
    'wrong': wrong,
    'star': star,
    'gear': gear.toList(),
  };

  static const _key = 'wordwar.dex';
  static Future<Map<String, WWRecord>> all() async {
    final s = (await SharedPreferences.getInstance()).getString(_key);
    if (s == null) return {};
    try {
      return {
        for (final e in (jsonDecode(s) as Map).entries)
          e.key as String: WWRecord.fromJson(e.value),
      };
    } catch (_) {
      return {};
    }
  }

  static Future<void> update(String term, void Function(WWRecord) f) async {
    final d = await all();
    f(d.putIfAbsent(term, WWRecord.new));
    await (await SharedPreferences.getInstance()).setString(
      _key,
      jsonEncode({for (final e in d.entries) e.key: e.value.toJson()}),
    );
  }

  /// 答錯寫回 App：加進我的單字（不佔額度）並照「再一次」排複習
  static void mistake(String term) {
    final e = Dict.lookup(term);
    if (e == null) return;
    final s = AppStore.shared;
    final w = s.word(term) ?? s.add(e, fromExam: true);
    if (w == null) return;
    s.addLog(
      ReviewLog(term: w.term, result: Grade.again.index, wasNew: w.isNew),
    );
    SRS.apply(Grade.again, w);
    s.save();
  }
}

class WWDexPage extends StatelessWidget {
  const WWDexPage({super.key});
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return NavPage(
      title: '單字圖鑑',
      slivers: [
        SliverToBoxAdapter(
          child: FutureBuilder<Map<String, WWRecord>>(
            future: WWRecord.all(),
            builder: (c, snap) {
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final rec = snap.data!.entries.toList()
                ..sort((a, b) => a.key.compareTo(b.key));
              // 照 iOS：空狀態也放在同一張卡片裡（SectionBox）
              if (rec.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: inkDecoration(
                      p,
                      fill: p.card,
                      radius: Radii.section,
                    ),
                    child: Text(
                      '還沒有紀錄，打一局就有了。',
                      style: TextStyle(color: p.sec),
                    ),
                  ),
                );
              }
              return Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Container(
                      decoration: inkDecoration(
                        p,
                        fill: p.card,
                        radius: Radii.section,
                      ),
                      child: Column(
                        children: [
                          for (final (i, r) in rec.indexed) ...[
                            if (i > 0) Divider(height: 1, color: p.separator),
                            Builder(
                              builder: (_) {
                                final e = Dict.lookup(r.key), x = r.value;
                                return Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Text(
                                            r.key,
                                            style: const TextStyle(
                                              fontSize: 17,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            e?.ipa ?? '',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: p.sec,
                                            ),
                                          ),
                                          const Spacer(),
                                          Text(
                                            '★' * x.star,
                                            style: const TextStyle(
                                              color: Colors.orange,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${e?.pos ?? ''}　${e?.zh.firstOrNull ?? ''}',
                                        style: const TextStyle(fontSize: 15),
                                      ),
                                      if (e != null && e.ex.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          e.ex,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: p.sec,
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 4),
                                      Text(
                                        '答對率 ${x.right * 100 ~/ (x.right + x.wrong == 0 ? 1 : x.right + x.wrong)}%（${x.right}／${x.right + x.wrong}）${x.gear.isEmpty ? '' : '　用過：${(x.gear.where(WWItem.known).map(WWItem.name).toList()..sort()).join('、')}'}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: p.sec,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
