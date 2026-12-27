// 設定 › 開發者選項：開關、示範資料和可以直接打開的畫面。只有「捲字 Dev」＋開發者帳號用得到。
// 示範內容和 iOS 的 Friends.swift、Groups.swift、BookWords.swift 相同。

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'app_update.dart';
import 'badges.dart';
import 'cloud.dart';
import 'dev_log.dart';
import 'ink.dart';
import 'models.dart';
import 'pro.dart';
import 'pro_celebration.dart';
import 'settings.dart';
import 'sf_icons.dart';
import 'store.dart';
import 'summary.dart';
import 'theme.dart';
import 'whats_new.dart';
import 'widgets.dart';

enum DevGroup {
  marks('課文自動標註', '沒有拍單字表的課文，直接用內建資料標在句子上。'),
  demo('示範資料', '用示範資料看畫面；新增、投稿等動作仍會連線。'),
  supporter('火星贊助者', '平常贊助過才會出現在成就裡。'),
  quota('雲端 AI 額度', null, exclusive: true),
  badges('成就徽章', null, exclusive: true),
  limit('單字超過上限', null, exclusive: true);

  const DevGroup(this.title, this.footer, {this.exclusive = false});
  final String title;
  final String? footer;

  /// 只能擇一
  final bool exclusive;
}

/// 還沒對外開放、或平常看不到的狀態，打開來測。其他人一律是關的。
/// 新增還沒開放的功能時在這裡加一項，用 devOn(DevSwitch.名稱) 判斷。iOS 的在 DevOptions.swift，兩邊要一起改
enum DevSwitch {
  markWords(DevGroup.marks, '標註重點單字'),
  markPhrases(DevGroup.marks, '標註片語'),
  markGrammar(DevGroup.marks, '標註文法句型'),
  friends(DevGroup.demo, '好友與積分榜'),
  groups(DevGroup.demo, '群組與共同清單'),
  bookWords(DevGroup.demo, '已公開的課本單字'),
  mySubmissions(DevGroup.demo, '我的投稿（未通過）'),
  stats(DevGroup.demo, '進階分析的數字'),
  marsBadge(DevGroup.supporter, '顯示徽章'),
  quotaUsing(DevGroup.quota, '使用中（32%、42%）'),
  quotaFull(DevGroup.quota, '今日已用完'),
  badgesMixed(DevGroup.badges, '全部取得，五種等級'),
  badgesTop(DevGroup.badges, '全部最高級'),
  badgesNone(DevGroup.badges, '全部未取得'),
  limitGrace(DevGroup.limit, '寬限期，還有 7 天'),
  limitPaused(DevGroup.limit, '已暫停新增');

  const DevSwitch(this.group, this.title);
  final DevGroup group;
  final String title;
}

/// 這個開關現在有沒有打開；一般使用者一律是 false
bool devOn(DevSwitch s) => isDevApp && ProStore.shared.dev(s);

Map<String, dynamic> _side(
  String name,
  String pid,
  int rating,
  int tier,
  String tierName, [
  Map<String, dynamic> more = const {},
]) => {
  'name': name,
  'pid': pid,
  'rating': rating,
  'tier': tier,
  'tier_name': tierName,
  ...more,
};

/// 伺服器還沒開通的功能，用示範資料回答。沒打開開關、或不是這幾個查詢就回 null，照常連線
Object? devDemo(String rpc) {
  if (rpc == 'ai_quota') {
    final full = devOn(DevSwitch.quotaFull);
    if (!full && !devOn(DevSwitch.quotaUsing)) return null;
    final now = DateTime.now().millisecondsSinceEpoch / 1000;
    return {
      'day': {'used': full ? 100 : 32, 'limit': 100, 'resets_at': now + 12000},
      'week': {'used': 210, 'limit': 500, 'resets_at': now + 300000},
    };
  }
  final on = switch (rpc) {
    'battle_friend_list' || 'battle_me' => devOn(DevSwitch.friends),
    'group_mine' || 'group_list_words' => devOn(DevSwitch.groups),
    'book_search' => devOn(DevSwitch.bookWords),
    'book_submissions_mine' => devOn(DevSwitch.mySubmissions),
    'book_words' || 'book_catalog' =>
      devOn(DevSwitch.bookWords) || devOn(DevSwitch.mySubmissions),
    _ => false,
  };
  if (!on) return null;
  return switch (rpc) {
    'battle_friend_list' => [
      _side('柚子', 'p1', 1342, 3, '至尊星耀', {'status': 'online'}),
      _side('單字狂人', 'p2', 1684, 5, '璀璨卷王', {'status': 'playing'}),
      _side('小海', 'p3', 1100, 2, '尊貴鉑金', {'status': 'offline'}),
      _side('阿光', 'p4', 1250, 3, '至尊星耀', {'status': 'online', 'room': 'AB12'}),
    ],
    'battle_me' => _side('HowWeiChi', 'a1b2c3d4e5', 1342, 3, '至尊星耀', {
      'wins': 12,
      'losses': 8,
      'draws': 1,
    }),
    'group_mine' => [
      {
        'id': 'g1',
        'name': '二年三班',
        'code': 'K7Q3P9XM',
        'owner': true,
        'members': [
          _side('HowWeiChi', 'me', 1342, 3, '至尊星耀', {'owner': true, 'me': true}),
          _side('單字狂人', 'p2', 1684, 5, '璀璨卷王'),
          _side('柚子', 'p1', 1342, 3, '至尊星耀'),
        ],
        'lists': [
          {'id': 5, 'name': '第一次段考', 'count': 2},
        ],
      },
    ],
    'group_list_words' => [
      {
        'w': 'harbor',
        'pos': 'n.',
        'zh': ['港口'],
      },
      {'w': 'dawn'},
    ],
    'book_search' => [
      {
        'id': 1,
        'publisher': '龍騰文化',
        'book': '高中英文 3',
        'lesson': 'L2',
        'word_count': 24,
        'catalog_id': 3,
        'lesson_no': 2,
      },
    ],
    'book_submissions_mine' => [
      {
        'id': 2,
        'publisher': '龍騰文化',
        'book': '高中英文 3',
        'lesson': 'L4',
        'word_count': 18,
        'catalog_id': 3,
        'lesson_no': 4,
        'status': 'rejected',
        'note': '第 3 個字的中文有誤',
      },
    ],
    'book_catalog' => [
      for (final n in const [1, 2, 3, 4, 5])
        {'id': n, 'publisher': '龍騰文化', 'book': '高中英文 $n', 'lessons': 9},
    ],
    'book_words' => [
      {
        'w': 'harbor',
        'pos': 'n.',
        'zh': ['港口'],
      },
      {
        'w': 'fragrance',
        'pos': 'n.',
        'zh': ['香氣'],
      },
    ],
    _ => null,
  };
}

/// 開發者選項 › 開啟畫面：平常一天或一版只出現一次的畫面
final List<(String, void Function(BuildContext))> devScreens = [
  (
    '連續學習慶祝頁',
    (c) => unawaited(
      presentFull(
        c,
        Builder(
          builder: (c) => PaperBackground(
            child: SafeArea(
              child: StreakView(
                stats: AppStore.shared.stats,
                onContinue: () => Navigator.of(c).pop(),
              ),
            ),
          ),
        ),
      ),
    ),
  ),
  (
    '本次更新內容',
    (c) => unawaited(() async {
      if (WhatsNew.items.isEmpty) await WhatsNew.refresh();
      if (!c.mounted) return;
      if (WhatsNew.items.isEmpty) return showAlert(c, '沒有更新內容');
      await presentSheet(
        c,
        (_) => WhatsNewTour(items: WhatsNew.items),
        height: 440,
      );
    }()),
  ),
  (
    '有新版本提醒',
    (c) => unawaited(
      AppUpdate.show(c, version: '9.9.9', build: 1, notes: '・示範用的更新項目\n・另一個項目'),
    ),
  ),
  ('付費頁', (c) => unawaited(presentFull(c, const ProPaywall()))),
  for (final (title, kind) in const [
    ('慶祝動畫：捲字 Pro', ProPurchaseKind.juango),
    ('慶祝動畫：GOs PRO', ProPurchaseKind.gos),
    ('慶祝動畫：考前衝刺包', ProPurchaseKind.pass180),
    ('慶祝動畫：火星贊助者', ProPurchaseKind.mars),
  ])
    (
      title,
      (c) => unawaited(presentFull(c, ProCelebrationPage(ProPurchase(kind)))),
    ),
];

class DevOptionsPage extends StatelessWidget {
  const DevOptionsPage({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ProStore.shared,
    builder: (context, _) {
      final p = Palette.of(context);
      final pro = ProStore.shared;
      return NavPage(
        title: '開發者選項',
        large: true,
        slivers: [
          Sec(
            header: 'Pro 功能',
            footer: '關閉「捲字 Pro」後整個 App 依免費版運作；也可以只關閉其中幾項。',
            children: [
              SwitchRow(
                title: '捲字 Pro',
                value: pro.devPro,
                onChanged: (v) => unawaited(pro.setDevPro(v)),
              ),
              if (pro.devPro)
                for (final f in ProFeature.values)
                  SwitchRow(
                    title: f.title,
                    value: !pro.devOff.contains(f),
                    onChanged: (v) => unawaited(pro.setDev(f, v)),
                  ),
            ],
          ),
          for (final g in DevGroup.values)
            Sec(
              header: g.title,
              footer: g.footer,
              children: [
                for (final s in DevSwitch.values)
                  if (s.group == g)
                    SwitchRow(
                      title: s.title,
                      value: pro.devOn.contains(s),
                      onChanged: (v) => unawaited(pro.setDevSwitch(s, v)),
                    ),
              ],
            ),
          Sec(
            header: '活動徽章',
            children: [
              RowTile(
                title: '查看徽章與慶祝動畫',
                chevron: true,
                onTap: () => pushPage(context, const DevBadgesPage()),
              ),
            ],
          ),
          Sec(
            header: '每日計畫',
            footer: '會真的改變單字程度，可於「每日計畫」改回。',
            children: [
              RowTile(
                title: '模擬 8 月初升級',
                titleColor: p.accent,
                onTap: () {
                  final s = AppSettings.shared;
                  s.levelYear = AppSettings.schoolYear(DateTime.now()) - 1;
                  final lv = s.raiseLevelForNewYear();
                  showAlert(
                    context,
                    lv == null ? '已是最高第 6 級，不再提高' : '單字程度已提高至${levelLabel(lv)}',
                  );
                },
              ),
            ],
          ),
          Sec(
            header: '紀錄',
            footer: '僅在點選「回報問題」時才會上傳 Log。',
            children: [
              RowTile(
                leading: Icon(SFIcons.docTextSearch, size: 22, color: p.ink),
                title: 'Log 紀錄',
                chevron: true,
                onTap: () => pushPage(context, const DevLogPage()),
              ),
              RowTile(
                leading: Icon(
                  SFIcons.exclamationmarkBubble,
                  size: 22,
                  color: p.ink,
                ),
                title: '回報問題',
                chevron: true,
                onTap: () => pushPage(context, const DevReportPage()),
              ),
            ],
          ),
          Sec(
            header: '開啟畫面',
            children: [
              for (final (title, open) in devScreens)
                RowTile(
                  title: title,
                  titleColor: p.accent,
                  onTap: () => open(context),
                ),
            ],
          ),
        ],
      );
    },
  );
}

/// 開發者選項 › 活動徽章：後台設定過的活動（草稿也有），點了就播慶祝動畫。
/// 清單來自伺服器的 dev_badges，只有開發帳號拿得到；在這裡看不影響自己的成就
class DevBadgesPage extends StatefulWidget {
  const DevBadgesPage({super.key});

  @override
  State<DevBadgesPage> createState() => _DevBadgesPageState();
}

class _DevBadgesPageState extends State<DevBadgesPage> {
  List<BadgeKind>? _badges;

  /// 每一枚現在的狀態
  final _steps = <String, String>{};
  String? _error;

  static const _names = {
    'draft': '草稿',
    'sent': '草稿',
    'seen': '草稿',
    'scheduled': '已預約',
    'live': '發送中',
    'stopped': '已停止',
  };

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final got = await Cloud.shared.rpc('dev_badges');
      if (!mounted) return;
      final list = got is List ? got : const <Object?>[];
      setState(() {
        _badges = eventBadges(list);
        for (final x in list) {
          if (x case {'id': final String id, 'step': final String step}) {
            _steps[id] = _names[step] ?? '';
          }
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = e is CloudFailure ? e.message : '無法載入');
      }
    }
  }

  void _play(BadgeKind k) {
    if (k.party == null) {
      showAlert(context, '這個活動沒有設定慶祝畫面');
      return;
    }
    unawaited(
      presentFull(
        context,
        ProCelebrationPage(ProPurchase(ProPurchaseKind.event, badge: k)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final badges = _badges;
    return NavPage(
      title: '活動徽章',
      large: true,
      slivers: [
        Sec(
          footer: '列出後台「活動」分頁的所有活動，點選即可播放慶祝動畫。在後台修改後，按「重新載入」更新。',
          children: [
            if (_error != null)
              RowTile(title: _error!, titleColor: p.sec)
            else if (badges == null)
              RowTile(title: '載入中…', titleColor: p.sec)
            else if (badges.isEmpty)
              RowTile(title: '還沒有活動', titleColor: p.sec)
            else
              for (final k in badges)
                RowTile(
                  leadingWidth: 52,
                  leading: MedalCoin(
                    kind: k,
                    tier: 1,
                    size: 52,
                    onTap: () => _play(k),
                  ),
                  title: k.title,
                  subtitle: [
                    _steps[k.id] ?? '',
                    k.note,
                  ].where((s) => s.isNotEmpty).join('・'),
                  chevron: true,
                  onTap: () => _play(k),
                ),
            RowTile(
              title: '重新載入',
              titleColor: p.accent,
              onTap: () => unawaited(_load()),
            ),
          ],
        ),
      ],
    );
  }
}
