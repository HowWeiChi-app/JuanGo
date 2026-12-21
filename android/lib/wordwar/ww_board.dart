// 本季排行（supabase/36_字庫戰爭排行.sql）：版面照單字對戰的賽季排行
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../battle.dart';
import '../cloud.dart';
import '../theme.dart';
import '../widgets.dart';
import 'ww_data.dart';

class WWBoardPage extends StatefulWidget {
  const WWBoardPage({super.key});
  @override
  State<WWBoardPage> createState() => _WWBoardPageState();
}

class _WWBoardPageState extends State<WWBoardPage> {
  final _battle = BattleModel();
  Map? board;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!Cloud.shared.signedIn) {
      setState(() => error = '請先登入才能看排行榜');
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final r = await Cloud.shared.rpc('wordwar_board', {
        'p_passed': prefs.getInt('wordwar.progress') ?? 0,
      }, const Duration(seconds: 10));
      if (mounted) {
        setState(() {
          board = r as Map;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = _clean(e));
    }
  }

  /// 照 iOS 的 BattleModel.clean：去掉結尾的錯誤代碼（例如「（23）」）
  String _clean(Object e) => '$e'.replaceFirst(RegExp(r'（\d+）$'), '');

  String _season(String k) {
    final p = k.split('-T');
    return p.length == 2 ? '${p[0]} S${p[1]}' : k;
  }

  String _title(int passed) {
    final all = WWStage.all;
    return passed > 0
        ? all[(passed < all.length ? passed : all.length) - 1].title
        : '—';
  }

  List<Widget> _rows(Palette p, List rows) => [
    for (final r in rows)
      PlayerMenu(
        model: _battle,
        pid: r['mine'] == true ? null : r['pid'] as String?,
        name: '${r['name']}',
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              SizedBox(
                width: 28,
                child: Text(
                  '${r['rank']}',
                  style: ts(
                    F.headline,
                    w: w6,
                    c: (r['rank'] as int? ?? 9) <= 3 ? p.accent : p.ink,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: r['mine'] == true
                      ? p.accent
                      : p.sec.withValues(alpha: .3),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  ('${r['name']}').isEmpty
                      ? '?'
                      : ('${r['name']}').characters.first,
                  style: ts(
                    F.sub,
                    w: w7,
                    c: r['mine'] == true ? p.onAccent : p.ink,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${r['name']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ts(F.sub, w: w6, c: p.ink),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      (r['passed'] as int) > 0
                          ? '已通過 ${_title(r['passed'])}'
                          : '尚未過關',
                      style: ts(F.cap, c: p.sec),
                    ),
                  ],
                ),
              ),
              Text(
                '${r['passed']}',
                style: ts(F.headline, w: w6, c: p.ink),
              ),
            ],
          ),
        ),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final b = board;
    if (b == null) {
      return NavPage(
        title: '賽季排行',
        slivers: [
          Sec(
            children: [
              if (error != null)
                RowTile(
                  title: '讀不到排行，再試一次',
                  subtitle: error,
                  titleColor: p.accent,
                  onTap: _load,
                )
              else
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator()),
                ),
            ],
          ),
        ],
      );
    }
    final rows = b['rows'] as List;
    // 照 iOS：自己在榜上才只提示長按；沒上榜時多一句「通過第一關就會上榜」
    final mineOnBoard = rows.any((r) => r['mine'] == true);
    return NavPage(
      title: '賽季排行',
      slivers: [
        Sec(
          header: '${_season(b['season'])} 即時排名',
          footer: mineOnBoard ? '長按暱稱可以檢舉或封鎖。' : '通過第一關就會上榜。長按暱稱可以檢舉或封鎖。',
          children: rows.isEmpty
              ? [RowTile(title: '這一季還沒有人上榜', titleColor: p.sec)]
              : _rows(p, rows),
        ),
        if (b['last'] != null && b['previous'] != null)
          Sec(
            header: '${_season(b['previous'])} 最終排名',
            children: _rows(p, b['last']),
          ),
      ],
    );
  }
}
