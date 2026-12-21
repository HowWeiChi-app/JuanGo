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
import 'sf_icons.dart';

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
  IconData get iconData => _icons[icon] ?? SFIcons.sparkles;
}

const _icons = <String, IconData>{
  'graduationcap': SFIcons.graduationcap,
  'arrow.triangle.2.circlepath': SFIcons.arrow2Circlepath,
  'square.and.arrow.down': SFIcons.arrowDownCircleFill,
  'arrow.down.circle': SFIcons.arrowDownCircleFill,
  'hand.tap': SFIcons.handTap,
  'burst': SFIcons.boltFill,
  'backpack': SFIcons.backpackFill,
  'forward': SFIcons.forwardFill,
  'arrow.left.arrow.right': SFIcons.arrowLeftRight,
  'list.bullet.clipboard': SFIcons.listBulletRectangle,
  'exclamationmark.triangle': SFIcons.exclamationmarkTriangleFill,
  'calendar': SFIcons.calendar,
  'gamecontroller': SFIcons.gamecontroller,
  'list.number': SFIcons.listNumber,
  'rectangle.stack': SFIcons.rectangleStack,
  'text.quote': SFIcons.textQuote,
  'flag.checkered': SFIcons.flag,
  'bolt.trianglebadge.exclamationmark': SFIcons.boltFill,
  'sparkles': SFIcons.sparkles,
};

class WhatsNew {
  // Android 的 build 號要跟著 versionCode 一路加上去（不能退），所以 1.1.0 的項目都記成 build 1：版號一樣就一起算。
  static List<WhatsNewItem> items =
      []; // 全部從 Supabase 的 juango_whats_new 讀（supabase/38_更新導覽.sql），App 裡沒有內建

  /// 從 Supabase 讀最新的項目（只取 all／android）；讀不到就維持原樣（不跳導覽）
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
      debugPrint('更新內容讀不到，不跳導覽：$e');
    }
  }

  /// debug 用：不管看過沒有，把雲端的項目全部顯示一次
  static Future<void> preview(BuildContext c) async {
    await refresh();
    if (items.isEmpty || !c.mounted) return;
    await presentSheet(c, (_) => WhatsNewTour(items: items), height: 440);
  }

  static String _key(WhatsNewItem i) => '${i.version} ${i.build}';

  /// 最新的那一項（版號、build 最大）
  static WhatsNewItem? _newest(List<WhatsNewItem> l) {
    WhatsNewItem? top;
    for (final i in l) {
      if (top == null ||
          AppUpdate.isNewer(i.version, i.build, top.version, top.build)) {
        top = i;
      }
    }
    return top;
  }

  /// 上次看到的最新一項（"版號 build"）之後、這一版以前的項目；空字串就是還沒看過任何一項
  static List<WhatsNewItem> since(String seen, [List<WhatsNewItem>? from]) {
    final parts = seen.split(' ');
    final (v, b) = parts.length == 2
        ? (parts[0], int.tryParse(parts[1]) ?? 0)
        : ('0', 0);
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
    await refresh();
    // 沒有記錄（全新安裝，或登入後從雲端同步回來的設定）也當成第一次：只記下目前最新一項，不跳整串舊項目
    final seen = p.getString('whatsNewSeen');
    if (!AppSettings.shared.onboarded || seen == null) {
      // 全新安裝沒有「新」的東西：記下目前最新一項（讀不到就記這一版全部看過），之後只跳之後新增的
      final n = _newest(items);
      await p.setString(
        'whatsNewSeen',
        n != null ? _key(n) : '$appVersion 1000',
      );
      return;
    }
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
        Text(
          '本次更新內容',
          style: ts(F.title2, w: w7, c: p.ink),
        ),
        Expanded(
          child: PageView.builder(
            controller: _page,
            itemCount: items.length,
            onPageChanged: (i) => setState(() => _i = i),
            itemBuilder: (_, k) => Padding(
              padding: const EdgeInsets.fromLTRB(32, 0, 32, 36),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(items[k].iconData, size: 52, color: p.accent),
                  const SizedBox(height: 14),
                  Text(
                    items[k].title,
                    textAlign: TextAlign.center,
                    style: ts(F.title3, w: w6, c: p.ink),
                  ),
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
        // 項目多時點點會超出寬度，縮小到放得下
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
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
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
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
