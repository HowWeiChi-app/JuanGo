// 本季排行（supabase/36_字庫戰爭排行.sql）：打開時順便回報自己的進度
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../cloud.dart';
import 'ww_data.dart';

class WWBoardPage extends StatefulWidget {
  const WWBoardPage({super.key});
  @override
  State<WWBoardPage> createState() => _WWBoardPageState();
}

class _WWBoardPageState extends State<WWBoardPage> {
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
      final r = await Cloud.shared.rpc('wordwar_board', {'p_passed': prefs.getInt('wordwar.progress') ?? 0}, const Duration(seconds: 10));
      if (mounted) setState(() { board = r as Map; error = null; });
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  String _season(String k) {
    final p = k.split('-T');
    return p.length == 2 ? '${p[0]} S${p[1]}' : k;
  }

  String _title(int passed) {
    final all = WWStage.all;
    return passed > 0 ? all[(passed < all.length ? passed : all.length) - 1].title : '—';
  }

  List<Widget> _rows(List rows) => [
        for (final r in rows)
          ListTile(
            leading: Text('${r['rank']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            title: Text('${r['name']}', style: TextStyle(fontWeight: r['mine'] == true ? FontWeight.bold : null)),
            subtitle: Text((r['passed'] as int) > 0 ? '已通過 ${_title(r['passed'])}' : '尚未過關'),
            trailing: Text('${r['passed']}', style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
      ];

  @override
  Widget build(BuildContext context) {
    final b = board;
    return Scaffold(
      appBar: AppBar(title: const Text('賽季排行')),
      body: b != null
          ? RefreshIndicator(
              onRefresh: _load,
              child: ListView(children: [
                Padding(padding: const EdgeInsets.all(16), child: Text('${_season(b['season'])} 即時排名', style: const TextStyle(fontWeight: FontWeight.bold))),
                if ((b['rows'] as List).isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('這一季還沒有人上榜')),
                ..._rows(b['rows']),
                if (b['last'] != null && b['previous'] != null) ...[
                  Padding(padding: const EdgeInsets.all(16), child: Text('${_season(b['previous'])} 最終排名', style: const TextStyle(fontWeight: FontWeight.bold))),
                  ..._rows(b['last']),
                ],
              ]),
            )
          : Center(
              child: error != null
                  ? Column(mainAxisSize: MainAxisSize.min, children: [Text(error!), TextButton(onPressed: _load, child: const Text('讀不到排行，再試一次'))])
                  : const CircularProgressIndicator()),
    );
  }
}
