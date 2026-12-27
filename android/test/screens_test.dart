// 走過每個主要畫面：小螢幕和大螢幕都不能爆版或丟例外。
// 加上 --dart-define=SHOTS=資料夾 會順便輸出截圖，方便和 iOS 版對照。

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:juango/explore_tab.dart';
import 'package:juango/models.dart';
import 'package:juango/ai_translate.dart';
import 'package:juango/badges.dart';
import 'package:juango/exam.dart';
import 'package:juango/lesson_scan.dart';
import 'package:juango/main.dart';
import 'package:juango/models.dart' show QType, ReviewLog;
import 'package:juango/profile_tab.dart';
import 'package:juango/pro.dart';
import 'package:juango/push.dart';
import 'package:juango/senses.dart';
import 'package:juango/services.dart';
import 'package:juango/sf_icons.dart';
import 'package:juango/settings.dart';
import 'package:juango/sheets.dart';
import 'package:juango/store.dart';
import 'package:juango/study_flow.dart';
import 'package:juango/summary.dart';
import 'package:juango/textbook.dart';
import 'package:juango/textbook_pages.dart';
import 'package:juango/theme.dart';
import 'package:juango/tour.dart';
import 'package:juango/widgets.dart';
import 'package:juango/textbook_structure.dart';
import 'package:juango/word_scan.dart';
import 'package:juango/word_scan_page.dart';
import 'package:juango/words_tab.dart' show WordSort;
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

const _shots = String.fromEnvironment('SHOTS');

/// 系統字級的倍數：--dart-define=SCALE=1.3 用 App 的上限把每個畫面跑一次，看有沒有擠壞
const _scale = String.fromEnvironment('SCALE', defaultValue: '1');
final _root = GlobalKey();

Future<void> _loadFonts() async {
  Future<void> load(String family, String path) async {
    final bytes = File(path).readAsBytesSync();
    await (FontLoader(
      family,
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }

  const sdk = '/opt/homebrew/share/flutter/bin/cache/artifacts/material_fonts';
  const cjk = '/System/Library/Fonts/Supplemental/Arial Unicode.ttf';
  await load('MaterialIcons', '$sdk/MaterialIcons-Regular.otf');
  await load('Roboto', cjk);
  await load('monospace', cjk);
  await load('serif', cjk);
  // App 自己的圖示和字型：截圖才是真的樣子，不是方框
  await load('JuanIcons', 'assets/fonts/JuanIcons.ttf');
  await load('Xiaolai', 'assets/fonts/Xiaolai.ttf');
  await load('PatrickHand', 'assets/fonts/PatrickHand.ttf');
  await load('Huninn', 'assets/fonts/Huninn-Regular.ttf');
  final cache = '${Platform.environment['HOME']}/.pub-cache/hosted/pub.dev';
  for (final d in Directory(cache).listSync()) {
    final f = '${d.path}/assets/CupertinoIcons.ttf';
    if (!d.path.contains('/cupertino_icons-') || !File(f).existsSync())
      continue;
    await load('packages/cupertino_icons/CupertinoIcons', f);
    await load('CupertinoIcons', f);
  }
}

extension on WidgetTester {
  Future<void> settle([int ms = 700]) async {
    await pump();
    await pump(Duration(milliseconds: ms));
    await pump(const Duration(milliseconds: 100));
  }

  // 矮螢幕上清單只建出看得到的幾列，找不到就往下、再往上捲
  Future<void> scrollTo(String text) async {
    for (final step in const [200.0, -200.0]) {
      for (var i = 0; i < 40 && find.text(text).evaluate().isEmpty; i++) {
        if (find.byType(Scrollable).evaluate().isEmpty) return;
        await drag(
          find.byType(Scrollable).last,
          Offset(0, -step),
          warnIfMissed: false,
        );
        await pump(const Duration(milliseconds: 50));
      }
    }
  }

  /// 頁首的圖示按鈕（例如設定頁的勾勾完成）沒有文字，用無障礙標籤找；找不到再退回文字
  Future<void> tapDone(String label) async {
    final bySem = find.bySemanticsLabel(label);
    if (bySem.evaluate().isNotEmpty) {
      await tap(bySem.first, warnIfMissed: false);
      await settle();
      return;
    }
    await tapText(label);
  }

  Future<void> tapText(String text) async {
    await scrollTo(text);
    await ensureVisible(find.text(text).first);
    await pump();
    await tap(find.text(text).first, warnIfMissed: false);
    await settle();
  }

  Future<void> tapIcon(IconData icon) async {
    await tap(find.byIcon(icon).first, warnIfMissed: false);
    await settle();
  }

  // 窄螢幕是底部分頁列，寬螢幕是側邊欄
  Future<void> tapTab(String label) async {
    final bar = find.byWidgetPredicate(
      (w) => w.key == const ValueKey('tabbar') || w is NavigationRail,
    );
    // 分頁列只留圖示：用無障礙標籤（「名稱\nTab i of n」）找，找不到再用文字
    final bySem = find.descendant(
      of: bar,
      matching: find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            (w.properties.label ?? '').split('\n').first == label,
      ),
    );
    final byText = find.descendant(of: bar, matching: find.text(label));
    await tap(bySem.evaluate().isNotEmpty ? bySem : byText);
    await settle();
  }

  Future<void> back() async {
    await binding.handlePopRoute();
    await settle();
  }

  Future<void> shot(String name) async {
    if (_shots.isEmpty) return;
    final box =
        _root.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await runAsync(() async {
      final image = await box.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_shots/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }
}

Future<void> _open(
  WidgetTester t,
  Size size, {
  bool onboarded = true,
  bool dark = false,
}) async {
  debugDisableShadows = _shots.isEmpty;
  t.platformDispatcher.textScaleFactorTestValue = double.parse(_scale);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.runAsync(() => resetState(onboarded: onboarded));
  if (onboarded) seedWords();
  AppSettings.shared.appearance = dark ? 2 : 1;
  t.view
    ..devicePixelRatio = 2
    ..physicalSize = size * 2
    ..padding = const FakeViewPadding(top: 64, bottom: 40);
  addTearDown(t.view.reset);
  await t.pumpWidget(
    RepaintBoundary(
      key: _root,
      child: ListenableBuilder(
        listenable: AppSettings.shared,
        builder: (_, _) => MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: AppSettings.shared.themeMode,
          home: const RootView(),
        ),
      ),
    ),
  );
  await t.settle();
}

Future<void> _close(WidgetTester t) async {
  await t.pumpWidget(const SizedBox.shrink());
  await t.pump(const Duration(seconds: 1));
  debugDisableShadows = true;
}

/// 測試環境不連伺服器：片語用 App 附的
Future<void> _loadPhrases() async {
  SenseStore.fileOverride = () async =>
      File('${Directory.systemTemp.createTempSync().path}/senses.json');
  SenseStore.bundledOverride = () async =>
      File('assets/phrases.json').readAsStringSync();
  await SenseStore.shared.load();
}

/// 假的課本照片（自己寫的句子）和上面每個字的位置
Future<(ScanResult, List<ScanWord>)> _fakePage() async {
  const w = 900, h = 1100;
  final page = img.Image(width: w, height: h);
  img.fill(page, color: img.ColorRgb8(250, 248, 240));
  final lines = <OcrLine>[];
  const text = [
    'The curious sailor left the harbor',
    'before dawn to explore a remote',
    'island. A gentle breeze carried',
    'the fragrance of wild flowers.',
    'Later they ran out of water.',
  ];
  for (final (i, line) in text.indexed) {
    final y = 120 + i * 110;
    var x = 60;
    final words = <TBWord>[];
    for (final word in line.split(' ')) {
      final width = word.runes.fold<int>(
        0,
        (n, c) => n + (img.arial48.characters[c]?.xAdvance ?? 20),
      );
      img.drawString(
        page,
        word,
        font: img.arial48,
        x: x,
        y: y,
        color: img.ColorRgb8(30, 30, 30),
      );
      words.add(TBWord(word, box: [x / w, y / h, width / w, 52 / h]));
      x += width + 18;
    }
    lines.add(OcrLine(words, ui.Rect.fromLTWH(60 / w, y / h, .8, 52 / h)));
  }
  final f = File(
    '${Directory.systemTemp.path}/juango_scan_${DateTime.now().microsecondsSinceEpoch}.png',
  )..writeAsBytesSync(img.encodePng(page));
  final words = buildScanWords(lines);
  return (
    ScanResult(
      path: f.path,
      size: const Size(900, 1100),
      words: words,
      phrases: buildScanPhrases(lines),
    ),
    words,
  );
}

void main() {
  setUpAll(() async {
    await setUpData();
    if (_shots.isNotEmpty) {
      await _loadFonts();
      Directory(_shots).createSync(recursive: true);
    }
  });

  testWidgets('探索換字：卡片跟著手指走，下一張接著進來，輕撥也換；再點分頁捲回最上方', (t) async {
    await _open(t, const Size(360, 680), dark: true);
    await t.tapTab('探索');
    ExploreCard card() => t.widget(find.byType(ExploreCard));
    final first = card().entry.w;
    final x = t.getTopLeft(find.byType(ExploreCard)).dx;
    // 拖到一半：第一張跟著手指，旁邊看得到第二張
    final g = await t.startGesture(t.getCenter(find.byType(ExploreCard)));
    await g.moveBy(const Offset(-30, 0));
    await g.moveBy(const Offset(-100, 0));
    await t.pump();
    expect(find.byType(ExploreCard), findsNWidgets(2));
    expect(t.getTopLeft(find.byType(ExploreCard).first).dx, lessThan(x - 90));
    await t.shot('swipe_mid');
    // 沒過一半就放開：回到原本那張
    await g.moveBy(const Offset(60, 0));
    await t.pump(const Duration(milliseconds: 300));
    await g.up();
    await t.settle(800);
    expect(card().entry.w, first);
    // 輕輕一撥就換一張，箭頭也滑得回來
    await t.fling(find.byType(ExploreCard), const Offset(-60, 0), 1200);
    await t.settle(800);
    expect(card().entry.w, isNot(first));
    expect(t.getTopLeft(find.byType(ExploreCard)).dx, x);
    card().onPrev();
    await t.settle(800);
    expect(card().entry.w, first);

    await t.tapTab('主頁');
    final page = find.byType(Scrollable).hitTestable().first;
    final pos = t.state<ScrollableState>(page).position;
    pos.jumpTo(pos.maxScrollExtent);
    await t.pump();
    expect(pos.pixels, greaterThan(0));
    await t.tapTab('主頁');
    await t.settle(700);
    expect(pos.pixels, 0);
    await _close(t);
  });

  for (final (label, size) in const [
    ('小', Size(360, 680)),
    ('大', Size(412, 892)),
    ('折疊展開', Size(673, 841)),
    ('平板直向', Size(800, 1280)),
    ('平板橫向', Size(1280, 800)),
    ('手機橫向', Size(892, 412)),
  ]) {
    final tag = '${size.width.toInt()}x${size.height.toInt()}';

    testWidgets('重複字（$label螢幕）：提示、合併、按不用就不再出現', (t) async {
      await _open(t, size);
      final store = AppStore.shared;
      Word junk(String term) => store.add(DictEntry.custom(term, '掃描的意思'))!
        ..srsLevel = 4
        ..reviewCount = 3;
      junk('decline tdiklaml');
      await t.tapTab('字庫');
      expect(find.text('decline tdiklaml → decline'), findsOneWidget);
      await t.shot('${tag}_words_duplicates');
      // 提示出現後，正確的字被換成另一個物件（同步、匯入）；字數沒變，進度仍要併到新的那個
      final old = store.word('decline')!;
      store.remove(old);
      store.add(DictEntry.custom('decline', '下降'));
      await t.settle();
      expect(identical(store.word('decline'), old), isFalse);
      await t.tap(find.text('合併至正確的單字'));
      await t.settle();
      await t.tap(find.text('合併並刪除重複的 1 筆'));
      await t.settle();
      expect(store.word('decline tdiklaml'), isNull);
      expect(store.word('decline')!.meanings, contains('掃描的意思'));
      expect(store.word('decline')!.srsLevel, 4);
      expect(find.textContaining('→'), findsNothing);

      junk('decline tdiklaml');
      await t.settle();
      await t.tap(find.text('不用'));
      await t.settle();
      expect(find.textContaining('→'), findsNothing);
      expect(store.word('decline tdiklaml'), isNotNull);
      await _close(t);
    });

    testWidgets('單字統整頁（$label螢幕）：可疑的字先確認再加入', (t) async {
      await _open(t, size);
      final (photo, _) = (await t.runAsync(() => _fakePage()))!;
      addTearDown(() => File(photo.path).deleteSync());
      int? added;
      final nav = Navigator.of(t.element(find.byType(MainTabs)));
      unawaited(
        nav.push(
          MaterialPageRoute<void>(
            builder: (_) => ScanWordsPage(
              result: ScanResult(
                path: photo.path,
                size: photo.size,
                words: const [],
                glossary: [
                  GlossaryEntry('garden', 'n.', ['花園']),
                  GlossaryEntry('renownea', 'adj.', ['著名的']),
                  GlossaryEntry('contemporary', 'adv.', ['當代的']),
                  GlossaryEntry('enthusiastic', 'adv.', ['熱情的']),
                ],
              ),
              onDone: (n) => added = n,
            ),
          ),
        ),
      );
      await t.settle();
      // 清單自己打開，可疑的排在最前面
      await t.pump(const Duration(seconds: 1));
      await t.settle();
      expect(find.text('請確認（3）'), findsOneWidget);
      expect(find.text('是不是「renowned」？'), findsOneWidget);
      expect(find.text('詞性是不是 adj.？'), findsNWidgets(2));
      await t.shot('${tag}_scan_check');
      // 矮螢幕上按鈕在清單下面，先捲到看得到
      Future<void> tap(String text) async {
        await t.ensureVisible(find.text(text).first);
        await t.settle();
        await t.tap(find.text(text).first);
        await t.settle();
      }

      await tap('改成 renowned');
      expect(find.text('是不是「renowned」？'), findsNothing);
      expect(find.text('詞性是不是 adj.？'), findsNWidgets(2));
      await tap('改成 adj.');
      expect(find.text('詞性是不是 adj.？'), findsOneWidget);

      // 還有沒確認的：先問一次，要加還是可以加
      await t.tap(find.text('加入').last);
      await t.settle();
      expect(find.text('1 個單字尚未確認'), findsOneWidget);
      expect(find.text('拼字或詞性可能有誤：enthusiastic'), findsOneWidget);
      await t.shot('${tag}_scan_check_ask');
      await t.tap(find.text('仍要加入'));
      await t.settle();
      await t.settle();
      expect(added, 4);
      final store = AppStore.shared;
      expect(store.word('renownea'), isNull);
      expect(store.word('renowned')!.pos, 'adj.');
      expect(store.word('contemporary')!.pos, 'adj.');
      expect(store.word('enthusiastic')!.pos, 'adv.');
      await _close(t);
    });

    testWidgets('拍照圈選（$label螢幕）：點字、畫圈、放大、篩選、看清單', (t) async {
      await _open(t, size);
      await t.runAsync(_loadPhrases);
      final photo = await t.runAsync(() => _fakePage());
      final (result, words) = photo!;
      addTearDown(() => File(result.path).deleteSync());
      int? added;
      final nav = Navigator.of(t.element(find.byType(MainTabs)));
      await t.runAsync(
        () => precacheImage(FileImage(File(result.path)), nav.context),
      );
      unawaited(
        nav.push(
          MaterialPageRoute<void>(
            builder: (_) =>
                ScanWordsPage(result: result, onDone: (n) => added = n),
          ),
        ),
      );
      await t.settle();
      expect(find.text('點按單字、片語或畫圈選取'), findsOneWidget);
      expect(find.textContaining('加入 '), findsNothing);
      await t.shot('${tag}_scan_0');

      // 照片上某個字的中心，換成螢幕座標
      Offset at(String text) {
        final box = t.getRect(find.byType(Image).last);
        final c = words.firstWhere((w) => w.text == text).box.center;
        return box.topLeft + Offset(c.dx * box.width, c.dy * box.height);
      }

      // 點一下選取，再點一下取消
      await t.tapAt(at('harbor'));
      await t.pump();
      expect(find.text('已選 1 個'), findsOneWidget);
      expect(find.text('加入 1 個'), findsOneWidget);
      await t.tapAt(at('harbor'));
      await t.pump();
      expect(find.text('點按單字、片語或畫圈選取'), findsOneWidget);

      // 點片語裡的字：先選整個片語，再點改選單字，再點取消
      await t.tapAt(at('out'));
      await t.pump();
      expect(find.text('run out'), findsOneWidget);
      await t.shot('${tag}_scan_phrase');
      await t.tapAt(at('out'));
      await t.pump();
      expect(find.text('run out'), findsNothing);
      expect(find.text('已選 1 個'), findsOneWidget);
      await t.tapAt(at('out'));
      await t.pump();
      expect(find.text('點按單字、片語或畫圈選取'), findsOneWidget);

      // 選要加入哪個清單，當場建立一個
      await t.tap(find.text('加入到'));
      await t.settle();
      await t.tap(find.text('建立新清單'));
      await t.settle();
      await t.enterText(find.byType(EditableText).last, '校外教學$tag');
      await t.pump();
      await t.tap(find.text('建立'));
      await t.settle();
      await t.settle();
      expect(find.text('校外教學$tag'), findsOneWidget);

      // 用手指圈起第一行：the 這種字不選
      final a = at('The'), b = at('harbor');
      final row = {
        for (final w in words.take(6))
          if (w.entry != null && !Candidates.stopwords.contains(w.key)) w.key,
      };
      expect(row, containsAll(['curious', 'sailor', 'harbor']));
      expect(row, isNot(contains('the')));
      final n = row.length;
      final finger = await t.startGesture(a + const Offset(-14, -9));
      for (final p in [
        b + const Offset(30, -9),
        b + const Offset(30, 9),
        a + const Offset(-14, 9),
        a + const Offset(-14, -8),
      ]) {
        await finger.moveTo(p);
      }
      await t.pump();
      await t.shot('${tag}_scan_1');
      await finger.up();
      await t.pump();
      expect(find.text('已選 $n 個'), findsOneWidget);
      expect(find.text('圈到 $n 個字'), findsOneWidget);
      await t.shot('${tag}_scan_2');
      await t.pump(const Duration(seconds: 2));
      expect(find.text('圈到 $n 個字'), findsNothing);

      // 兩指放大：不會多選字，可以還原
      final mid = t.getRect(find.byType(Image).last).center;
      final f1 = await t.startGesture(mid - const Offset(20, 0), pointer: 11);
      final f2 = await t.startGesture(mid + const Offset(20, 0), pointer: 12);
      await f1.moveTo(mid - const Offset(50, 0));
      await f2.moveTo(mid + const Offset(50, 0));
      await f1.up();
      await f2.up();
      await t.pump();
      expect(find.text('已選 $n 個'), findsOneWidget);
      expect(find.bySemanticsLabel('還原縮放'), findsOneWidget);
      await t.shot('${tag}_scan_3');
      await t.tap(find.bySemanticsLabel('還原縮放'));
      await t.pump();
      expect(find.bySemanticsLabel('還原縮放'), findsNothing);

      // 篩選選單：點詞性不會關掉
      await t.tap(find.bySemanticsLabel(RegExp('^篩選')));
      await t.settle();
      expect(find.text('最低等級'), findsOneWidget);
      await t.tap(find.text('動詞'));
      await t.settle();
      expect(find.text('最低等級'), findsOneWidget);
      await t.shot('${tag}_scan_4');
      await t.tapAt(const Offset(4, 4));
      await t.settle();
      expect(find.text('最低等級'), findsNothing);
      expect(find.textContaining('動詞・未加入'), findsWidgets);

      // 清單：列出選的字和意思，按「加入」後回報數量
      await t.tap(find.text('看清單'));
      await t.settle();
      await t.shot('${tag}_scan_5');
      await t.tap(find.text('加入').last);
      await t.settle();
      await t.settle();
      expect(find.byType(ScanWordsPage), findsNothing);
      expect(added, n);
      expect(AppStore.shared.word('harbor')?.inMyWords, isTrue);
      final list = AppStore.shared.lists.singleWhere(
        (l) => l.name == '校外教學$tag',
      );
      expect(AppStore.shared.wordsIn(list).length, n);
      await _close(t);
    });

    testWidgets('新手導覽（$label螢幕）：每一步都亮起該介紹的地方，說明卡完整在畫面內', (t) async {
      await _open(t, size);
      unawaited(Tour.start(t.element(find.byType(MainTabs))));
      for (final (i, step) in Tour.steps.indexed) {
        for (var n = 0; n < 30 && Tour.lit.value != step.id; n++) {
          await t.pump(const Duration(milliseconds: 100));
        }
        expect(Tour.lit.value, step.id);
        await t.settle();
        final last = i == Tour.steps.length - 1;
        final next = last ? step.tab : Tour.steps[i + 1].tab;
        final button = find.text(
          last
              ? '看 AI 功能'
              : next != step.tab
              ? '前往「${Tour.tabs[next].$2}」'
              : '下一步',
        );
        expect(find.text('「${Tour.tabs[step.tab].$2}」分頁'), findsOneWidget);
        final screen = Offset.zero & size;
        for (final f in [find.text(step.text), button]) {
          final r = t.getRect(f);
          expect(screen.contains(r.topLeft), isTrue, reason: step.id);
          expect(screen.contains(r.bottomRight), isTrue, reason: step.id);
        }
        expect(find.text(last ? '完成' : '略過'), findsOneWidget);
        await t.shot('${tag}_tour_$i');
        await t.tap(button);
        await t.pump();
      }
      await t.settle();
      expect(find.byType(TourOverlay), findsNothing);
      expect(Tour.lit.value, isNull);
      // 最後一步直接打開設定裡的「AI 功能」，返回會回到設定
      await t.settle();
      await t.settle();
      expect(find.text('AI 翻譯'), findsOneWidget);
      await t.shot('${tag}_tour_ai');
      await t.binding.handlePopRoute();
      await t.settle();
      await t.settle();
      expect(find.text('AI 翻譯'), findsNothing);
      // 橫向螢幕很矮，只看設定最上面那一區
      expect(find.text('好友與群組'), findsOneWidget);
      await _close(t);
    });

    testWidgets('初始設定（$label螢幕）', (t) async {
      await _open(t, size, onboarded: false);
      await t.shot('${tag}_welcome_intro');
      await t.settle(2400);
      await t.shot('${tag}_welcome_login');
      await t.tapText('暫不登入');
      await t.settle(600);
      await t.shot('${tag}_onboard_0_language');
      await t.tapText('18 題程度測驗・約 3 分鐘');
      await t.shot('${tag}_onboard_1_test');
      await t.tapText('不知道');
      await t.pump(const Duration(milliseconds: 300));
      await t.shot('${tag}_onboard_1_answered');
      await t.settle(1400);
      await t.tapText('略過');
      await t.shot('${tag}_onboard_2_result');
      await t.tapText('設定學習目標');
      await t.shot('${tag}_onboard_3_goal');
      await t.tapText('繼續');
      await t.shot('${tag}_onboard_4_theme');
      await t.tapText('完成並開始使用');
      expect(AppSettings.shared.onboarded, isTrue);
      expect(find.byType(MainTabs), findsOneWidget);
      await _close(t);
    });

    testWidgets('五個分頁（$label螢幕）', (t) async {
      await _open(t, size);
      await t.shot('${tag}_tab_home');
      await t.tapTab('探索');
      await t.shot('${tag}_tab_explore');
      await t.tapTab('新增');
      await t.shot('${tag}_tab_add');
      await t.tapTab('字庫');
      await t.shot('${tag}_tab_words');
      await t.tapText('清單');
      await t.shot('${tag}_words_lists');
      bool addBook(Widget w) => w is OwnBarIcon && w.label == '新增書籍';
      expect(find.byWidgetPredicate(addBook), findsNothing);
      await t.tapText('課文');
      expect(find.byWidgetPredicate(addBook), findsOneWidget);
      await t.tapText('內建字庫');
      await t.shot('${tag}_words_decks');
      await t.tapText('全部 10');
      await t.tapText('efficient');
      await t.shot('${tag}_word_detail');
      await t.tapIcon(SFIcons.ellipsis);
      await t.shot('${tag}_menu_word');
      await t.tapText('編輯詳細資料');
      await t.shot('${tag}_word_edit');
      await t.tapIcon(SFIcons.xmark);
      await t.tapIcon(SFIcons.ellipsis);
      await t.tapText('回報問題');
      await t.shot('${tag}_word_report');
      await t.tapIcon(SFIcons.xmark);
      await t.back();
      await t.tapIcon(SFIcons.checklist);
      await t.tapText('efficient');
      expect(find.text('刪除 1 個'), findsOneWidget);
      await t.shot('${tag}_words_batch');
      await t.tapIcon(SFIcons.checkmark);
      await t.tapTab('我的');
      await t.shot('${tag}_tab_profile');
      await t.tapIcon(SFIcons.sliderHorizontal3);
      await t.shot('${tag}_settings');
      await t.tapText('通知');
      await t.back();
      await t.tapText('發音與震動');
      expect(find.text('練習與探索時自動朗讀'), findsOneWidget);
      expect(find.text('開啟單字詳情時自動朗讀'), findsOneWidget);
      await t.shot('${tag}_settings_sound');
      await t.back();
      await t.tapText('顯示內容');
      expect(find.text('顯示例句翻譯'), findsOneWidget);
      await t.shot('${tag}_settings_display');
      await t.back();
      await t.tapDone('完成');
      await _close(t);
    });

    testWidgets('成就（$label螢幕）：左右滑拿到的，點進去看全部', (t) async {
      await _open(t, size);
      await t.tapTab('我的');
      final page = find
          .descendant(
            of: find.byType(ProfileTab),
            matching: find.byType(Scrollable),
          )
          .first;
      await t.scrollUntilVisible(find.text('成就'), 200, scrollable: page);
      await t.settle();
      // 新使用者一枚都沒有：給入口，不是空白一塊
      expect(find.text('已取得 0 / 12'), findsOneWidget);
      expect(find.text('尚未取得徽章，點這裡看有哪些'), findsOneWidget);
      final now = DateTime.now();
      for (var d = 0; d < 40; d++) {
        for (final h in [6, 12, 23]) {
          AppStore.shared.addLog(
            ReviewLog(
              term: 'benefit',
              result: 2,
              wasNew: false,
              date: DateTime(now.year, now.month, now.day - d, h),
            ),
          );
        }
      }
      AppStore.shared.save();
      await t.settle();
      final shelf = find.byType(BadgeShelf);
      final coins = find.descendant(
        of: shelf,
        matching: find.byType(MedalCoin),
      );
      expect(coins, findsAtLeast(5));
      await t.shot('${tag}_badge_shelf');
      final before = t.getTopLeft(coins.first).dx;
      await t.drag(coins.at(1), const Offset(-160, 0));
      await t.settle();
      // 寬螢幕全部放得下，就不用滑
      if (size.width < 500) {
        expect(t.getTopLeft(coins.first).dx, lessThan(before));
      }
      await t.tapText('成就');
      expect(find.byType(BadgesPage), findsOneWidget);
      await t.shot('${tag}_badge_page');
      expect(find.text('連續練習的天數'), findsOneWidget);
      expect(find.bySemanticsLabel('返回'), findsWidgets);
      await t.back();
      expect(find.byType(BadgesPage), findsNothing);
      await _close(t);
    });

    testWidgets('設定：通知被關掉（$label螢幕）', (t) async {
      await _open(t, size);
      await t.tapTab('我的');
      await t.tapIcon(SFIcons.sliderHorizontal3);
      AppSettings.shared.update((x) => x.reminderOn = true);
      Reminders.denied.value = true;
      await t.settle();
      await t.scrollTo('通知');
      expect(find.text('通知未開啟'), findsOneWidget);
      await t.shot('${tag}_settings_blocked');
      await t.tapText('通知');
      expect(find.text('通知未開啟，將無法收到提醒。'), findsOneWidget);
      expect(find.text('開啟系統設定'), findsOneWidget);
      await t.shot('${tag}_settings_reminder_blocked');
      // 公告通知：兩個都開著時「開啟系統設定」只出現一次；只剩公告時移到公告那一區
      expect(find.text('公告通知'), findsNothing); // 沒有推播設定的 App 不顯示
      Push.shared.available = true;
      await Push.shared.set(true);
      Reminders.denied.value = true;
      await t.settle();
      expect(find.text('通知未開啟，將無法收到公告。', skipOffstage: false), findsOneWidget);
      expect(find.text('開啟系統設定', skipOffstage: false), findsOneWidget);
      await t.shot('${tag}_settings_notifications');
      AppSettings.shared.update((x) => x.reminderOn = false);
      await t.settle();
      expect(find.text('開啟系統設定', skipOffstage: false), findsOneWidget);
      Reminders.denied.value = false;
      await t.settle();
      expect(
        find.text('新功能、活動與服務異動時通知您。', skipOffstage: false),
        findsOneWidget,
      );
      Reminders.denied.value = true;
      AppSettings.shared.update((x) => x.reminderOn = true);
      await Push.shared.set(false);
      Reminders.denied.value = true;
      await t.settle();
      // 點了公告通知：顯示全文，有網頁才多一顆「查看」
      unawaited(
        showAnnouncement(t.element(find.byType(MainTabs)), {
          'announcement': '1',
          'title': '系統維護公告',
          'body': '今晚十點到十一點暫停單字對戰。',
          'url': 'https://howweichi.me/juango/',
        }),
      );
      await t.settle();
      expect(find.text('查看'), findsOneWidget);
      await t.shot('${tag}_announcement');
      await t.tapText('關閉');
      Push.shared.available = false;
      // 提醒關掉就不用提示
      AppSettings.shared.update((x) => x.reminderOn = false);
      await t.settle();
      expect(find.text('開啟系統設定'), findsNothing);
      Reminders.denied.value = false;
      await t.back();
      await t.tapDone('完成');
      await _close(t);
    });

    testWidgets('設定：教學、重設與清除（$label螢幕）', (t) async {
      await _open(t, size);
      await t.tapTab('我的');
      await t.tapIcon(SFIcons.sliderHorizontal3);
      Future<void> reveal(String text) async {
        await t.tapText(text);
      }

      AppSettings.shared.update(
        (x) => x
          ..studyRulesSeen = true
          ..exploreTipsDone = true,
      );
      await reveal('重做初始設定');
      expect(find.text('重做初始設定？'), findsOneWidget);
      await t.shot('${tag}_settings_replay');
      await t.tapText('取消');
      expect(AppSettings.shared.onboarded, isTrue);
      await reveal('重看練習教學');
      expect(AppSettings.shared.studyRulesSeen, isFalse);
      expect(AppSettings.shared.exploreTipsDone, isFalse);
      await t.tapText('好');
      await t.shot('${tag}_settings_help');

      final words = AppStore.shared.words.length;
      await reveal('清除所有單字與紀錄');
      expect(find.textContaining('包含雲端及其他裝置'), findsOneWidget);
      await t.shot('${tag}_settings_wipe');
      await t.tapText('取消');
      expect(AppStore.shared.words.length, words);
      await reveal('重設所有學習進度');
      expect(find.textContaining('進度與紀錄歸零'), findsOneWidget);
      await t.tapText('取消');
      expect(AppStore.shared.logs, isNotEmpty);

      await reveal('重做初始設定');
      await t.tapText('開始');
      expect(AppSettings.shared.onboarded, isFalse);
      await _close(t);
    });

    testWidgets('考前倒數（$label螢幕）', (t) async {
      await _open(t, size);
      final now = DateTime.now();
      AppSettings.shared.update(
        (x) => x
          ..examOn = true
          ..examDate = DateTime(now.year, now.month, now.day + 60),
      );
      await t.settle();
      expect(find.text('距學測還有 60 天'), findsOneWidget);
      await t.shot('${tag}_countdown_home');
      await t.tapTab('我的');
      await t.tapIcon(SFIcons.sliderHorizontal3);
      await t.scrollTo('每日計畫');
      expect(find.textContaining('學測倒數・今天'), findsOneWidget);
      await t.tapText('每日計畫');
      // 倒數開著：顯示算出來的新字數，不能手動加減
      final plan = ExamPlan.of(
        AppSettings.shared,
        AppStore.shared.words,
        AppStore.shared.stats.newToday,
      )!;
      await t.scrollUntilVisible(
        find.textContaining('由考前倒數自動決定'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('${plan.perDay} 個 / 天'), findsOneWidget);
      expect(find.byIcon(SFIcons.plus), findsNothing);
      await t.shot('${tag}_countdown_settings');
      await t.tapText('考試日期');
      await t.shot('${tag}_countdown_date');
      await t.tapDone('完成');
      await t.back();
      await t.tapDone('完成');
      AppSettings.shared.update((x) => x.examOn = false);
      await _close(t);
    });

    testWidgets('捲字 Pro（$label螢幕）', (t) async {
      await _open(t, size);
      await t.tapTab('我的');
      await t.tapIcon(SFIcons.sliderHorizontal3);
      await t.tapText('捲字 Pro');
      await t.shot('${tag}_pro_settings');
      // 開發版的 Pro 綁在登入的帳號上；測試沒有登入，所以跟免費版一樣，也看不到開發者選項
      expect(find.text('免費版'), findsOneWidget);
      expect(find.text('開發版：已解鎖所有 Pro 功能'), findsNothing);
      expect(find.text('開發者選項'), findsNothing);
      await t.tapText('查看 Pro 方案');
      await t.shot('${tag}_pro_paywall');
      // 商店還沒開通：沒有試用資格，不顯示「免費試用」
      expect(find.text('免費試用 7 天'), findsNothing);
      await t.tapText('更多方案');
      await t.shot('${tag}_pro_more');
      expect(find.text('180 天考前衝刺包'), findsOneWidget);
      // 沒登入也能買；測試裡沒有商店，所以說明商店還沒開通，價格顯示「—」
      expect(find.textContaining('NT'), findsNothing);
      await t.tapText('訂閱 GOs PRO');
      expect(find.text('請先登入'), findsNothing);
      expect(find.text(ProStore.notOpen), findsOneWidget);
      await t.shot('${tag}_pro_buy');
      await _close(t);
    });

    testWidgets('選單從按鈕本身展開、不回彈（$label螢幕）', (t) async {
      await _open(t, size);
      late BuildContext button;
      unawaited(
        Navigator.of(t.element(find.byType(MainTabs))).push(
          MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              body: Align(
                alignment: const Alignment(.9, -.7),
                child: Builder(
                  builder: (c) {
                    button = c;
                    return const SizedBox(width: 44, height: 44);
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await t.settle();
      final box = button.findRenderObject()! as RenderBox;
      final from = box.localToGlobal(Offset.zero) & box.size;
      var picked = 0;
      unawaited(
        showAppMenu(button, [
          MenuEntry('重新命名', icon: SFIcons.pencil, onTap: () => picked++),
          MenuEntry('刪除', destructive: true, onTap: () {}),
        ]),
      );
      await t.pump();
      final panel = find
          .ancestor(of: find.text('重新命名'), matching: find.byType(Positioned))
          .first;
      // 第一格就是按鈕的大小和位置，然後一路長大、不超過最後的大小
      expect(t.getRect(panel), rectMoreOrLessEquals(from, epsilon: .5));
      var last = 0.0;
      for (var i = 0; i < 24; i++) {
        await t.pump(const Duration(milliseconds: 16));
        final r = t.getRect(panel);
        expect(r.top, moreOrLessEquals(from.top));
        expect(r.right, moreOrLessEquals(from.right, epsilon: .5));
        expect(r.height, greaterThanOrEqualTo(last));
        expect(r.width, lessThanOrEqualTo(260.01));
        last = r.height;
        if (i == 5) await t.shot('${tag}_menu_opening');
      }
      expect(
        last,
        moreOrLessEquals(16 + 44 * 2 * double.parse(_scale), epsilon: .1),
      );
      await t.shot('${tag}_menu');
      await t.tap(find.text('重新命名'));
      await t.settle();
      expect(picked, 1);
      expect(find.text('刪除'), findsNothing);
      await _close(t);
    });

    testWidgets('探索與字庫的選單（$label螢幕）：兩行的選項不擠壞，選了就換', (t) async {
      await _open(t, size);
      Finder tapOf(String label) =>
          find.byWidgetPredicate((w) => w is Tap && w.label == label);
      await t.tapTab('探索');
      await t.tap(tapOf('切換字庫'));
      await t.settle();
      await t.shot('${tag}_menu_deck');
      final subs = find.textContaining('個單字・');
      expect(subs, findsWidgets);
      // 展開時按鈕藏起來，收回後要再出現
      double shown() => t
          .widget<Opacity>(
            find
                .ancestor(
                  of: tapOf('切換字庫'),
                  matching: find.byWidgetPredicate(
                    (w) => w is Opacity && w.child is Builder,
                  ),
                )
                .first,
          )
          .opacity;
      expect(shown(), 0);
      await t.back();
      expect(subs, findsNothing);
      expect(shown(), 1);
      await t.tap(tapOf('篩選'));
      await t.settle();
      await t.shot('${tag}_menu_filter');
      await t.tap(find.text('動詞'));
      await t.settle();
      // 篩選可以連續選：選了不收起，馬上打勾
      expect(find.text('動詞'), findsOneWidget);
      await t.shot('${tag}_menu_filter_on');
      await t.back();
      await t.tapTab('字庫');
      await t.tapIcon(SFIcons.arrowUpArrowDown);
      await t.shot('${tag}_menu_sort');
      await t.tap(find.text(WordSort.alpha.label).last);
      await t.settle();
      expect(AppSettings.shared.wordSort, WordSort.alpha.name);
      await _close(t);
    });

    testWidgets('主頁沒有字庫戰爭的入口（$label螢幕）', (t) async {
      await _open(t, size);
      await t.scrollUntilVisible(
        find.text('單字對戰'),
        200,
        // 平板和橫向的側欄也能捲，要指定主頁那一個
        scrollable: find
            .ancestor(
              of: find.text('開始今日學習'),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('字庫戰爭'), findsNothing);
      expect(Tour.steps.where((s) => s.title == '字庫戰爭'), isEmpty);
      await _close(t);
    });

    testWidgets('關於與授權（$label螢幕）', (t) async {
      await _open(t, size);
      await t.tapTab('我的');
      await t.tapIcon(SFIcons.sliderHorizontal3);
      await t.scrollUntilVisible(
        find.text('關於與授權'),
        400,
        scrollable: find.byType(Scrollable).last,
      );
      await t.tapText('關於與授權');
      await t.scrollTo('多益');
      expect(find.text('多益'), findsOneWidget);
      await t.shot('${tag}_about');
      await t.scrollUntilVisible(
        find.text('開放原始碼套件授權'),
        400,
        scrollable: find.byType(Scrollable).last,
      );
      await t.tapText('開放原始碼套件授權');
      await t.shot('${tag}_about_licenses');
      await _close(t);
    });

    testWidgets('考古題（$label螢幕）', (t) async {
      await _open(t, size);
      // 上一個尺寸做到一半的進度會保存下來，這裡從頭做
      final first = ExamStore.all.first;
      for (final section in first.sections) {
        await ExamStore.keep(first, section, 0, const {});
      }
      presentFull(
        t.element(find.byType(MainTabs)),
        ExamView(exam: ExamStore.all.first),
      );
      await t.settle();
      await t.shot('${tag}_exam_menu');
      await t.tapText('詞彙題');
      await t.shot('${tag}_exam_vocab');
      await t.tapText('不知道');
      await t.shot('${tag}_exam_wrong');
      await t.tapIcon(SFIcons.chevronLeft);
      expect(find.textContaining('作答中，已答 1 題'), findsOneWidget);
      await t.tapText('文意選填');
      await t.shot('${tag}_exam_fill');
      await t.tapIcon(SFIcons.chevronLeft);
      await t.tapText('閱讀測驗');
      await t.shot('${tag}_exam_reading');
      await t.tap(find.bySemanticsLabel('展開題目').first, warnIfMissed: false);
      await t.pumpAndSettle();
      await t.shot('${tag}_exam_reading_open');
      await _close(t);
    });

    testWidgets('統測和會考考古題（$label螢幕）', (t) async {
      await _open(t, size);
      await ExamStore.choose(ExamKind.tve);
      await t.settle();
      await t.scrollTo('115 學年度統測英文');
      await t.ensureVisible(find.text('115 學年度統測英文'));
      await t.shot('${tag}_exam_home_tve');
      expect(find.text('115 學年度學測英文'), findsNothing);
      for (final (kind, section) in [
        (ExamKind.tve, '對話題'),
        (ExamKind.tve, '閱讀測驗'),
        (ExamKind.cap, '單題'),
        (ExamKind.cap, '克漏字'),
      ]) {
        final exam = ExamStore.all.firstWhere((e) => e.kind == kind);
        await ExamStore.keep(exam, section, 0, const {});
        presentFull(t.element(find.byType(MainTabs)), ExamView(exam: exam));
        await t.settle();
        await t.tapText(section);
        await t.shot('${tag}_exam_${kind.name}_$section');
        if (section == '單題') {
          // 每題各有選項：上一題的答案不能讓這一題的選項變淡
          await t.tapText('不知道');
          await t.tapText('下一題');
          final options = t.widgetList<AnswerOption>(find.byType(AnswerOption));
          expect(options, isNotEmpty);
          expect(options.map((o) => o.state).toSet(), {AnswerState.idle});
        }
        await t.tapIcon(SFIcons.chevronLeft);
        await t.tapIcon(SFIcons.xmark);
      }
      await ExamStore.choose(ExamKind.gsat);
      await _close(t);
    });

    testWidgets('課文（$label螢幕）：翻譯這段、粗體字補意思', (t) async {
      await _open(t, size);
      Shelf.shared.ephemeral = true;
      var online = true;
      AiTranslate.fake = (s) async =>
          online ? (s.contains(' ') ? '花園很安靜。' : '佐爾帕') : null;
      addTearDown(() {
        Shelf.shared.ephemeral = false;
        AiTranslate.fake = null;
      });
      final shelf = Shelf.shared;
      final lesson = shelf.addLesson(
        shelf.addBook('示範課本二', '英文').id,
        'Bold Words',
      );
      await shelf.addPage(
        lesson.id,
        TBContent([
          TBParagraph([
            TBSentence([
              for (final w in 'The zorpal garden is quiet today.'.split(' '))
                TBWord(w, bold: w == 'zorpal', conf: 1),
            ]),
          ]),
        ]),
        const [],
      );
      pushOverTabs(
        t.element(find.byType(MainTabs)),
        LessonReaderPage(lessonId: lesson.id),
      );
      await t.settle();
      final line = find.textContaining('zorpal garden', findRichText: true);
      await t.longPress(line.first);
      await t.settle();
      await t.shot('${tag}_menu_paragraph');
      online = false;
      await t.tapText('翻譯這段');
      expect(find.text('翻譯未完成，請連接網路後再試一次。'), findsOneWidget);
      online = true;
      await t.tapText('再試一次');
      expect(find.text('花園很安靜。'), findsOneWidget);
      await t.shot('${tag}_lesson_translate');
      await t.tapIcon(SFIcons.xmark);

      await t.tap(find.textContaining('本課生字').first);
      await t.settle();
      expect(find.text('中文待確認'), findsOneWidget);
      await t.scrollTo('以 AI 補充 1 個單字的意思');
      await t.tapText('以 AI 補充 1 個單字的意思');
      expect(find.text('佐爾帕'), findsOneWidget);
      expect(find.text('AI 補充'), findsOneWidget);
      expect(find.textContaining('以 AI 補充'), findsNothing);
      await t.shot('${tag}_lesson_bold');
      await _close(t);
    });

    testWidgets('課文（$label螢幕）：沒有單字表也直接標在句子上', (t) async {
      await _open(t, size);
      Shelf.shared.ephemeral = true;
      addTearDown(() => Shelf.shared.ephemeral = false);
      await t.runAsync(() async {
        await _loadPhrases();
        await LessonScan.load(
          File('assets/grammar_patterns.json').readAsStringSync(),
        );
      });
      final shelf = Shelf.shared;
      LessonScan.enabled = true;
      addTearDown(() => LessonScan.enabled = false);
      final lesson = shelf.addLesson(
        shelf.addBook('示範課本', '英文').id,
        'A Quiet Garden',
      );
      // 自己寫的短文
      await shelf.addPage(
        lesson.id,
        TBContent([
          for (final para in const [
            [
              'Despite the noise outside, the garden is so quiet that visitors whisper.',
              'In fact, few people are aware of its complicated history.',
            ],
            [
              'It is hard to exaggerate how much the volunteers invest in the place.',
              'They not only plant flowers but also identify rare insects.',
            ],
          ])
            TBParagraph([
              for (final s in para)
                TBSentence([for (final w in s.split(' ')) TBWord(w)]),
            ]),
        ]),
        const [],
      );
      pushOverTabs(
        t.element(find.byType(MainTabs)),
        LessonReaderPage(lessonId: lesson.id),
      );
      await t.settle();
      expect(find.text('重點單字'), findsOneWidget);
      expect(find.text('文法重點 4'), findsOneWidget);
      await t.shot('${tag}_lesson');
      await t.tapText('文法重點 4');
      await t.shot('${tag}_lesson_grammar');
      await t.tapDone('完成');
      await t.tap(find.textContaining('本課生字').first);
      await t.settle();
      expect(find.text('回到課文'), findsOneWidget);
      await t.shot('${tag}_lesson_words');
      // 關閉時（目前的預設）：課文不標、沒有文法按鈕，生字頁照舊列大考和多益字
      LessonScan.enabled = false;
      shelf.marksCache.clear();
      await t.tapText('回到課文');
      expect(find.text('重點單字'), findsNothing);
      expect(find.textContaining('文法重點'), findsNothing);
      await t.shot('${tag}_lesson_off');
      await t.tap(find.textContaining('本課生字').first);
      await t.settle();
      expect(find.text('本課生字'), findsWidgets);
      expect(find.text('重點單字'), findsNothing);
      await t.shot('${tag}_lesson_words_off');
      await t.tapText('回到課文');
      // 點片語裡的字：單字面板有片語那一列，點進去是整個片語
      Offset? word;
      for (final e in find.byType(RichText).evaluate()) {
        final r = e.renderObject! as RenderParagraph;
        final i = r.text.toPlainText().indexOf('aware of');
        if (i < 0) continue;
        final box = r
            .getBoxesForSelection(
              TextSelection(baseOffset: i, extentOffset: i + 5),
            )
            .first;
        word = r.localToGlobal(box.toRect().center);
      }
      await t.tapAt(word!);
      await t.settle();
      await t.tapText('be aware of');
      await t.shot('${tag}_lesson_phrase');
      await t.scrollTo('課文中的句子');
      expect(find.text('課文中的句子'), findsOneWidget);
      // 加入時帶課文那一句當例句
      // 大字級時按鈕在片語視窗最底下，先捲到底（下面還疊著單字視窗，有同名的按鈕）
      await t.drag(find.text('課文中的句子'), const Offset(0, -600));
      await t.settle();
      final add = find.text('加入我的單字').last;
      await t.ensureVisible(add);
      await t.settle();
      await t.tap(add);
      await t.settle();
      expect(AppStore.shared.word('be aware of')?.example, contains('history'));
      await _close(t);
      shelf.deleteBook(shelf.liveBooks.first.id);
    });

    testWidgets('連續學習畫面（$label螢幕）', (t) async {
      await _open(t, size);
      final context = t.element(find.byType(MainTabs));
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => Material(
            child: StreakView(stats: AppStore.shared.stats, onContinue: () {}),
          ),
        ),
      );
      await t.settle();
      expect(find.text('連續學習'), findsOneWidget);
      await t.shot('${tag}_streak');
      await _close(t);
    });

    testWidgets('練習一整輪（$label螢幕）', (t) async {
      await _open(t, size);
      AppSettings.shared.studyRulesSeen = true;
      final context = t.element(find.byType(MainTabs));
      startStudy(context, '今日學習', AppStore.shared.wordList);
      await t.settle();
      await t.shot('${tag}_study_setup');
      // 「不知道」的字會排回後面，所以用手動挑選的拼字題走到底：想不起來 → 翻卡片 → 會
      await t.tapText('手動挑選');
      await t.shot('${tag}_study_custom');
      // 手動挑選現在先選分類（精實），展開後再取消克漏字、取消翻卡片，只剩拼單字
      await t.tapText('精實');
      await t.tapText(QType.cloze.label);
      await t.tapText(QType.flashcard.label);
      await t.tapText('開始練習');
      final seen = <String>{};
      final bars = <String, (Offset, Offset)>{};
      Future<void> once(String name) async {
        if (!seen.add(name)) return;
        await t.shot('${tag}_study_$name');
        final heart = find.byWidgetPredicate(
          (w) => w is Tap && (w.label == '喜歡' || w.label == '取消喜歡'),
        );
        if (heart.evaluate().isEmpty) return;
        expect(t.getSize(heart).shortestSide, greaterThanOrEqualTo(46));
        bars[name] = (t.getTopLeft(find.text('復原')), t.getTopLeft(heart));
      }

      var finished = false;
      for (var i = 0; i < 80 && !finished; i++) {
        bool has(String text) => find.text(text).evaluate().isNotEmpty;
        if (has('本輪已完成')) {
          await once('summary');
          finished = true;
        } else if (has('連續學習') && has('繼續')) {
          await once('streak');
          await t.tapText('繼續');
        } else if (has('下一題')) {
          await once('answered');
          await t.tapText('下一題');
        } else if (has('想不起來')) {
          await once('spelling');
          await t.tapText('想不起來');
        } else if (has('不知道')) {
          await once('choice');
          await t.tapText('不知道');
        } else if (has('會')) {
          await once('flashcard');
          await t.tapText('會');
        } else {
          await t.settle(1500);
        }
      }
      expect(finished, isTrue, reason: '這一輪沒有走到總結頁');
      // 換題型時復原和愛心不能跳位置（手機只給直向，橫向不管）
      expect(bars.keys, containsAll(['flashcard', 'spelling']));
      if (size.height > 500) {
        expect(bars.values.toSet(), hasLength(1), reason: '$bars');
      }
      await t.tapText('結束');
      expect(find.text('本輪已完成'), findsNothing);
      await _close(t);
    });

    testWidgets('彈出視窗（$label螢幕）', (t) async {
      await _open(t, size);
      final context = t.element(find.byType(MainTabs));
      showWordConfirm(context, 'maintain');
      await t.settle();
      await t.shot('${tag}_sheet_word');
      await t.back();
      showAddToList(context, (_) {});
      await t.settle();
      await t.shot('${tag}_sheet_list');
      await t.back();
      showTimeWheel(context, 20 * 60 + 30, (_) {});
      await t.settle();
      await t.shot('${tag}_sheet_time');
      await t.tapDone('完成');
      showWordDetail(context, AppStore.shared.word('maintain')!);
      await t.settle();
      await t.shot('${tag}_sheet_detail');
      await t.back();
      confirmAction(
        context,
        '刪除 3 個單字？',
        message: '這些單字的學習進度將一併刪除；每日練習紀錄會保留。',
        label: '刪除',
        onConfirm: () {},
      );
      await t.settle();
      await t.shot('${tag}_alert');
      await t.back();
      await _close(t);
    });
  }

  testWidgets('深色模式', (t) async {
    await _open(t, const Size(412, 892), dark: true);
    await t.shot('dark_home');
    await t.tapTab('我的');
    await t.shot('dark_profile');
    await _close(t);
  });
}
