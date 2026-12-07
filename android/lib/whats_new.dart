// 更新後的「本次更新內容」導覽（對照 ios/JuanGo/Updates.swift 的 WhatsNew）：
// 版號或 build 變了的時候出現一次，全新安裝不出現。
// 出新版時在 items 最前面加上該版的項目（舊的保留），跳版更新的人才看得到中間的重點。
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_update.dart';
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
  final IconData icon;
  final String title, body;
}

class WhatsNew {
  // Android 的 build 號要跟著 versionCode 一路加上去（不能退），所以 1.1.0 的項目都記成 build 1：版號一樣就一起算。
  static const items = <WhatsNewItem>[
    WhatsNewItem(1, '1.1.0', Icons.school_outlined, '教學關', '第一次玩字庫戰爭會先走一場教學，每樣新東西第一次遇到都有說明；對局裡也能隨時看玩法。'),
    WhatsNewItem(1, '1.1.0', Icons.autorenew_rounded, '補給與遭遇', '補給三選一同時拿角色和裝備；遭遇事件新增野外休息、路邊拾荒，戰鬥敵人可點擊看各波屬性。'),
    WhatsNewItem(1, '1.1.0', Icons.download_rounded, '更多內容可下載', '裝備、投資策略與戰鬥數值日後可直接線上更新。'),
    WhatsNewItem(1, '1.1.0', Icons.arrow_circle_down_rounded, '遊戲更新下載', '字庫戰爭有新數值時會詢問，下載完才能玩。'),
    WhatsNewItem(1, '1.1.0', Icons.touch_app_outlined, '備戰畫面調整', '裝備列可左右捲動，旁邊直接購買裝備。'),
    WhatsNewItem(1, '1.1.0', Icons.bolt_rounded, '更多段攻擊', '一次出手打 6 到 8 段。'),
    WhatsNewItem(1, '1.1.0', Icons.backpack_outlined, '裝備改版', '每個角色三件，拖到角色上裝備；新增疊層裝備和詞性徽章。'),
    WhatsNewItem(1, '1.1.0', Icons.bolt_rounded, '傷害改版', '多段攻擊、幸運與暴擊，各羈絆打不同傷害，魔王分擔給小怪。'),
    WhatsNewItem(1, '1.1.0', Icons.fast_forward_rounded, '行動條與詞條', '延後和提前在行動條標示；每一階都有詞條。'),
    WhatsNewItem(1, '1.1.0', Icons.swap_horiz_rounded, '敵人屬性與拉條手', '打中弱點讓敵人延後，有些單字能拉隊友提前行動。'),
    WhatsNewItem(1, '1.1.0', Icons.list_alt_rounded, '戰鬥詳情與結算', '戰鬥中可看陣容和傷害分布，打完看金幣明細。'),
    WhatsNewItem(1, '1.1.0', Icons.warning_amber_rounded, '詞條提示與裝備綁定', '開局列出詞條；J5 起裝備綁定角色。'),
    WhatsNewItem(1, '1.1.0', Icons.calendar_month_rounded, '換季改成退階', '換季退三個大階，不再歸零。'),
    WhatsNewItem(1, '1.1.0', Icons.sports_esports_outlined, '字庫戰爭', '招募單字組隊闖關，回合制，免費版每天 1 場。'),
    WhatsNewItem(1, '1.1.0', Icons.format_list_numbered_rounded, '字庫戰爭排行', '每四個月一季，可以看本季和上季排名。'),
    WhatsNewItem(1, '1.1.0', Icons.style_outlined, '單字遊戲', '單字對戰和字庫戰爭放在首頁同一區。'),
    WhatsNewItem(14, '1.0.0', Icons.format_quote_rounded, '例句重新編寫', '依單字級別與大考程度調整難度。'),
    WhatsNewItem(14, '1.0.0', Icons.autorenew_rounded, '換一句改善', '換出的句子不再重複，難度符合字級。'),
    WhatsNewItem(14, '1.0.0', Icons.arrow_circle_down_rounded, '線上內容更新', '單字和考古題的修正可以直接下載。'),
    WhatsNewItem(14, '1.0.0', Icons.flag_outlined, '對戰照段位出題', '段位越高，單字級別越高。'),
  ];

  static String get stamp => '$appVersion $appBuild';

  /// 上次看過的版本之後、這一版以前的所有項目；舊格式只記 build 號（當成 1.0.0）
  static List<WhatsNewItem> since(String seen) {
    final parts = seen.split(' ');
    final (v, b) = parts.length == 2
        ? (parts[0], int.tryParse(parts[1]) ?? 0)
        : (seen.isEmpty ? '0' : '1.0.0', int.tryParse(seen) ?? 0);
    return [
      for (final i in items)
        if (AppUpdate.isNewer(i.version, i.build, v, b) &&
            !AppUpdate.isNewer(i.version, i.build, appVersion, appBuild))
          i,
    ];
  }

  /// 打開 App 時呼叫：全新安裝只記下版本，不跳；版號或 build 變了才跳一次
  static Future<void> check(BuildContext Function() context) async {
    final p = await SharedPreferences.getInstance();
    final seen = p.getString('whatsNewBuild') ?? '';
    if (!AppSettings.shared.onboarded) {
      await p.setString('whatsNewBuild', stamp);
      return;
    }
    if (seen == stamp) return;
    final list = since(seen);
    if (list.isNotEmpty) {
      final c = context();
      if (c.mounted) {
        await presentSheet(c, (_) => WhatsNewTour(items: list), height: 440);
      }
    }
    await p.setString('whatsNewBuild', stamp);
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
                  Icon(items[k].icon, size: 52, color: p.accent),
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
