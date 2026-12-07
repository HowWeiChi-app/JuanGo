// 更新後的「本次更新內容」導覽（對照 ios/JuanGo/Updates.swift 的 WhatsNew）：
// 版號或 build 變了的時候出現一次，全新安裝不出現。
// 出新版時在 items 最前面加上該版的項目（舊的保留），跳版更新的人才看得到中間的重點。
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_update.dart';
import 'cloud.dart';
import 'settings.dart';
import 'theme.dart';
import 'widgets.dart';
import 'word_report.dart';

class WhatsNewItem {
  const WhatsNewItem(
    this.build,
    this.version,
    this.icon,
    this.title,
    this.body,
  );
  final int build;
  final String version;
  final String icon; // SF Symbols 的名字（跟雲端同一套），用 iconData 換成 Android 圖示
  final String title, body;
  IconData get iconData => _icons[icon] ?? Icons.auto_awesome_rounded;
}

const _icons = <String, IconData>{
  'graduationcap': Icons.school_outlined,
  'arrow.triangle.2.circlepath': Icons.autorenew_rounded,
  'square.and.arrow.down': Icons.download_rounded,
  'arrow.down.circle': Icons.arrow_circle_down_rounded,
  'hand.tap': Icons.touch_app_outlined,
  'burst': Icons.bolt_rounded,
  'backpack': Icons.backpack_outlined,
  'forward': Icons.fast_forward_rounded,
  'arrow.left.arrow.right': Icons.swap_horiz_rounded,
  'list.bullet.clipboard': Icons.list_alt_rounded,
  'exclamationmark.triangle': Icons.warning_amber_rounded,
  'calendar': Icons.calendar_month_rounded,
  'gamecontroller': Icons.sports_esports_outlined,
  'list.number': Icons.format_list_numbered_rounded,
  'rectangle.stack': Icons.style_outlined,
  'text.quote': Icons.format_quote_rounded,
  'flag.checkered': Icons.flag_outlined,
  'bolt.trianglebadge.exclamationmark': Icons.bolt_rounded,
  'sparkles': Icons.auto_awesome_rounded,
};

class WhatsNew {
  // Android 的 build 號要跟著 versionCode 一路加上去（不能退），所以 1.1.0 的項目都記成 build 1：版號一樣就一起算。
  /// App 內建的一份：雲端讀不到（離線）時用。平常從 Supabase 的 juango_whats_new 讀（supabase/38_更新導覽.sql）
  static const bundled = <WhatsNewItem>[
    WhatsNewItem(1, '1.1.0', 'bolt.trianglebadge.exclamationmark', '敵人傷害浮動與致命突襲', '敵人每一下傷害在範圍內抽取；新詞條「致命突襲」讓敵人可能暴擊。'),
    WhatsNewItem(1, '1.1.0', 'graduationcap', '教學關', '第一次玩字庫戰爭會先走一場教學，每樣新東西第一次遇到都有說明；對局裡也能隨時看玩法。'),
    WhatsNewItem(1, '1.1.0', 'arrow.triangle.2.circlepath', '補給與遭遇', '補給三選一同時拿角色和裝備；遭遇事件新增野外休息、路邊拾荒，戰鬥敵人可點擊看各波屬性。'),
    WhatsNewItem(1, '1.1.0', 'square.and.arrow.down', '更多內容可下載', '裝備、投資策略與戰鬥數值日後可直接線上更新。'),
    WhatsNewItem(1, '1.1.0', 'arrow.down.circle', '遊戲更新下載', '字庫戰爭有新數值時會詢問，下載完才能玩。'),
    WhatsNewItem(1, '1.1.0', 'hand.tap', '備戰畫面調整', '裝備列可左右捲動，旁邊直接購買裝備。'),
    WhatsNewItem(1, '1.1.0', 'burst', '更多段攻擊', '一次出手打 6 到 8 段。'),
    WhatsNewItem(1, '1.1.0', 'backpack', '裝備改版', '每個角色三件，拖到角色上裝備；新增疊層裝備和詞性徽章。'),
    WhatsNewItem(1, '1.1.0', 'burst', '傷害改版', '多段攻擊、幸運與暴擊，各羈絆打不同傷害，魔王分擔給小怪。'),
    WhatsNewItem(1, '1.1.0', 'forward', '行動條與詞條', '延後和提前在行動條標示；每一階都有詞條。'),
    WhatsNewItem(1, '1.1.0', 'arrow.left.arrow.right', '敵人屬性與拉條手', '打中弱點讓敵人延後，有些單字能拉隊友提前行動。'),
    WhatsNewItem(1, '1.1.0', 'list.bullet.clipboard', '戰鬥詳情與結算', '戰鬥中可看陣容和傷害分布，打完看金幣明細。'),
    WhatsNewItem(1, '1.1.0', 'exclamationmark.triangle', '詞條提示與裝備綁定', '開局列出詞條；J5 起裝備綁定角色。'),
    WhatsNewItem(1, '1.1.0', 'calendar', '換季改成退階', '換季退三個大階，不再歸零。'),
    WhatsNewItem(1, '1.1.0', 'gamecontroller', '字庫戰爭', '招募單字組隊闖關，回合制，免費版每天 1 場。'),
    WhatsNewItem(1, '1.1.0', 'list.number', '字庫戰爭排行', '每四個月一季，可以看本季和上季排名。'),
    WhatsNewItem(1, '1.1.0', 'rectangle.stack', '單字遊戲', '單字對戰和字庫戰爭放在首頁同一區。'),
    WhatsNewItem(14, '1.0.0', 'text.quote', '例句重新編寫', '依單字級別與大考程度調整難度。'),
    WhatsNewItem(14, '1.0.0', 'arrow.triangle.2.circlepath', '換一句改善', '換出的句子不再重複，難度符合字級。'),
    WhatsNewItem(14, '1.0.0', 'arrow.down.circle', '線上內容更新', '單字和考古題的修正可以直接下載。'),
    WhatsNewItem(14, '1.0.0', 'flag.checkered', '對戰照段位出題', '段位越高，單字級別越高。'),
  ];

  static List<WhatsNewItem> items = bundled;

  /// 從 Supabase 讀最新的項目（只取 all／android）；讀不到就用內建的
  static Future<void> refresh() async {
    try {
      final r = await http
          .get(
            Uri.parse(
              '${CloudConfig.url}/rest/v1/juango_whats_new?select=version,build,icon,title,body'
              '&platform=in.(all,android)&order=sort.desc&limit=200',
            ),
            headers: {'apikey': CloudConfig.key},
          )
          .timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return;
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      if (j is! List || j.isEmpty) return;
      items = [
        for (final e in j.whereType<Map>())
          WhatsNewItem(
            (e['build'] as num).toInt(),
            '${e['version']}',
            '${e['icon']}',
            '${e['title']}',
            '${e['body']}',
          ),
      ];
    } catch (e) {
      debugPrint('更新內容讀不到，用內建的：$e');
    }
  }

  static String _key(WhatsNewItem i) => '${i.version} ${i.build}';

  /// 最新的那一項（版號、build 最大）
  static WhatsNewItem? _newest(List<WhatsNewItem> l) {
    WhatsNewItem? top;
    for (final i in l) {
      if (top == null || AppUpdate.isNewer(i.version, i.build, top.version, top.build)) top = i;
    }
    return top;
  }

  /// 上次看到的最新一項（"版號 build"）之後、這一版以前的項目；空字串就是還沒看過任何一項
  static List<WhatsNewItem> since(String seen, [List<WhatsNewItem>? from]) {
    final parts = seen.split(' ');
    final (v, b) = parts.length == 2 ? (parts[0], int.tryParse(parts[1]) ?? 0) : ('0', 0);
    final list = [
      for (final i in from ?? items)
        if (AppUpdate.isNewer(i.version, i.build, v, b) &&
            // 還沒發的版本不顯示；同版號的項目 build 不比（Android 的 build 是 versionCode，跟項目的號碼無關）
            AppUpdate.isNewer(appVersion, 1 << 30, i.version, 0))
          i,
    ];
    return list;
  }

  /// 打開 App 時呼叫：全新安裝只記下目前最新一項，不跳；有沒看過的項目才跳一次
  static Future<void> check(BuildContext Function() context) async {
    final p = await SharedPreferences.getInstance();
    if (!AppSettings.shared.onboarded) {
      final n = _newest(items);
      if (n != null) await p.setString('whatsNewSeen', _key(n));
      return;
    }
    await refresh();
    final list = since(p.getString('whatsNewSeen') ?? '');
    if (list.isEmpty) return;
    final c = context();
    if (c.mounted) {
      await presentSheet(c, (_) => WhatsNewTour(items: list), height: 440);
    }
    await p.setString('whatsNewSeen', _key(_newest(items)!));
  }
}

class WhatsNewTour extends StatefulWidget {
  const WhatsNewTour({super.key, required this.items});
  final List<WhatsNewItem> items;
  @override
  State<WhatsNewTour> createState() => _WhatsNewTourState();
}

class _WhatsNewTourState extends State<WhatsNewTour> {
  final _page = PageController();
  int _i = 0;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final items = widget.items;
    final last = _i >= items.length - 1;
    return Column(
      children: [
        const SizedBox(height: 28),
        Text('本次更新內容', style: ts(F.title2, w: w7, c: p.ink)),
        Expanded(
          child: PageView.builder(
            controller: _page,
            itemCount: items.length,
            onPageChanged: (i) => setState(() => _i = i),
            itemBuilder: (_, k) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(items[k].iconData, size: 52, color: p.accent),
                  const SizedBox(height: 14),
                  Text(items[k].title, style: ts(F.title3, w: w6, c: p.ink)),
                  const SizedBox(height: 14),
                  Text(
                    items[k].body,
                    textAlign: TextAlign.center,
                    style: ts(F.body, c: p.sec),
                  ),
                ],
              ),
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var k = 0; k < items.length; k++)
              Container(
                width: 7,
                height: 7,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: k == _i ? p.accent : p.fill,
                ),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 20),
          child: PrimaryButton(
            label: last ? '開始使用' : '下一步',
            onTap: () => last
                ? Navigator.of(context).pop()
                : _page.nextPage(
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOut,
                  ),
          ),
        ),
      ],
    );
  }
}
