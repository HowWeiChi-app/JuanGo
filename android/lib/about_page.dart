import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'pro.dart';
import 'theme.dart';
import 'widgets.dart';

/// 設定 › 關於與授權：單字表和考古題的來源、授權和隱私說明
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  static const _ceec = ('大考中心網站', 'https://www.ceec.edu.tw');
  static const _sources = [
    ('大考詞彙與分級', '大學入學考試中心《高中英文參考詞彙表》，僅供非營利學習使用。', [_ceec]),
    (
      '英文考古題',
      '111 到 115 年的學測（大學入學考試中心）、統測（技專校院入學測驗中心）與國中教育會考（國立臺灣師範大學心理與教育測驗研究發展中心）公布的英文試題與參考答案，僅供學習使用。',
      [
        _ceec,
        ('技專校院入學測驗中心', 'https://www.tcte.edu.tw'),
        ('國中教育會考', 'https://cap.rcpet.edu.tw'),
      ],
    ),
    (
      '國中小 1200',
      '教育部《十二年國民基本教育課程綱要 語文領域－英語文》附錄五表一「基本 1,200 字」。',
      <(String, String)>[],
    ),
    (
      '多益',
      'TOEIC Service List 1.2，作者 Browne, C. 與 Culligan, B.，以 CC BY-SA 4.0 授權。捲字中源自該清單的多益標記同樣以 CC BY-SA 4.0 提供。',
      [
        (
          'TOEIC Service List',
          'https://newgeneralservicelist.com/toeic-service-list',
        ),
        ('CC BY-SA 4.0', 'https://creativecommons.org/licenses/by-sa/4.0/'),
      ],
    ),
    (
      '雅思、托福、中文解釋與音標',
      '整理自 ECDICT（作者 skywind3000），MIT 授權，並轉換為繁體中文（台灣用語）。內容可能有誤，可於單字頁自行修改。',
      [('ECDICT', 'https://github.com/skywind3000/ECDICT')],
    ),
    (
      '圖示與插圖',
      '分頁圖示、部分介面圖示、插圖、段位與成就徽章，以及 QR code 樣式由 HowWeiChi 設計。其餘圖示為 Cupertino Icons（MIT）與 Material Icons（Apache 2.0）。',
      <(String, String)>[],
    ),
    (
      '字型',
      '小賴字體（LXGW）、Patrick Hand（Patrick Wagesreiter）與粉圓 Huninn（justfont），皆以 SIL Open Font License 1.1 授權，全文請見「開放原始碼套件授權」。',
      [
        ('小賴字體', 'https://github.com/lxgw/kose-font'),
        ('粉圓', 'https://github.com/justfont/Huninn'),
      ],
    ),
  ];

  static Future<void> _open(String url) =>
      launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    Widget link(String label, String url) => Tap(
      onTap: () => _open(url),
      child: Text(
        label,
        style: ts(F.foot, w: w6, c: p.accent),
      ),
    );
    return NavPage(
      title: '關於與授權',
      large: true,
      slivers: [
        Sec(
          header: '關於我們',
          footer: '本 App 由學生開發，並非任何學校的官方服務。',
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'HowWeiChi 是師大附中學生的自主學習專案，捲字 JuanGo 由我們設計與開發。',
                style: ts(F.sub, c: p.ink),
              ),
            ),
            RowTile(
              title: '認識 HowWeiChi',
              titleColor: p.accent,
              onTap: () => _open('https://howweichi.me/about/'),
            ),
            RowTile(
              title: '聯絡我們',
              titleColor: p.accent,
              onTap: () => _open('https://howweichi.me/contact/'),
            ),
            RowTile(
              title: 'Instagram @howweichi.co',
              titleColor: p.accent,
              onTap: () => _open('https://www.instagram.com/howweichi.co'),
            ),
          ],
        ),
        Sec(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                '大考詞彙、分級與考古題永久免費，不受任何付費限制。捲字 Pro 係針對 App 功能收費，並非針對上述內容收費。',
                style: ts(F.sub, c: p.ink),
              ),
            ),
          ],
        ),
        Sec(
          header: '資料來源與授權',
          children: [
            for (final (title, body, links) in _sources)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: ts(F.sub, w: w6, c: p.ink),
                    ),
                    const SizedBox(height: 4),
                    Text(body, style: ts(F.foot, c: p.sec)),
                    if (links.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 16,
                        runSpacing: 4,
                        children: [for (final (l, u) in links) link(l, u)],
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
        Sec(
          header: '隱私',
          footer: '資料儲存於此裝置，登入後同步至雲端。開啟雲端 AI 時，字典未收錄的單字，以及錯因分析所需的練習紀錄，會傳送至 Claude AI。',
          children: [
            RowTile(
              title: '隱私權政策',
              titleColor: p.accent,
              onTap: () => _open(ProStore.privacy.toString()),
            ),
            RowTile(
              title: '服務條款',
              titleColor: p.accent,
              onTap: () => _open(ProStore.terms.toString()),
            ),
            RowTile(
              title: 'GitHub 原始碼',
              titleColor: p.accent,
              onTap: () => _open('https://github.com/HowWeiChi-app/JuanGo'),
            ),
            RowTile(
              title: '開放原始碼套件授權',
              chevron: true,
              onTap: () => pushPage(context, const _Licenses()),
            ),
          ],
        ),
      ],
    );
  }
}

/// App 用到的開放原始碼套件，各自的授權全文
class _Licenses extends StatelessWidget {
  const _Licenses();

  /// 內建字型的授權全文：Flutter 只會自動收套件的，字型要自己加
  static const _fonts = {
    '小賴字體 Xiaolai': 'assets/fonts/Xiaolai-OFL.txt',
    'Patrick Hand': 'assets/fonts/PatrickHand-OFL.txt',
    '粉圓 Huninn': 'assets/fonts/LICENSE-Huninn-OFL.txt',
  };
  static bool _added = false;

  static Future<Map<String, List<String>>> _load() async {
    if (!_added) {
      _added = true;
      LicenseRegistry.addLicense(() async* {
        for (final MapEntry(:key, :value) in _fonts.entries) {
          yield LicenseEntryWithLineBreaks([
            key,
          ], await rootBundle.loadString(value));
        }
      });
    }
    final out = <String, List<String>>{};
    await for (final l in LicenseRegistry.licenses) {
      final text = l.paragraphs
          .map((p) => '${'  ' * p.indent.clamp(0, 8)}${p.text}')
          .join('\n\n');
      for (final pkg in l.packages) {
        (out[pkg] ??= []).add(text);
      }
    }
    return Map.fromEntries(
      out.entries.toList()
        ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase())),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return FutureBuilder(
      future: _load(),
      builder: (context, snap) {
        final all = snap.data;
        return NavPage(
          title: '套件授權',
          large: true,
          slivers: [
            Sec(
              children: [
                if (all == null)
                  RowTile(title: '讀取中…', titleColor: p.sec)
                else if (all.isEmpty)
                  RowTile(title: '沒有套件授權資料', titleColor: p.sec)
                else
                  for (final e in all.entries)
                    RowTile(
                      title: e.key,
                      value: e.value.length > 1 ? '${e.value.length} 份' : null,
                      chevron: true,
                      onTap: () => pushPage(
                        context,
                        _LicenseText(name: e.key, texts: e.value),
                      ),
                    ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _LicenseText extends StatelessWidget {
  const _LicenseText({required this.name, required this.texts});
  final String name;
  final List<String> texts;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return NavPage(
      title: name,
      slivers: [
        for (final t in texts)
          Sec(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(t, style: ts(F.foot, c: p.ink)),
              ),
            ],
          ),
      ],
    );
  }
}
