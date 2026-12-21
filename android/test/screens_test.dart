// 走過每個主要畫面：小螢幕和大螢幕都不能爆版或丟例外。
// 加上 --dart-define=SHOTS=資料夾 會順便輸出截圖，方便和 iOS 版對照。

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:juango/exam.dart';
import 'package:juango/main.dart';
import 'package:juango/models.dart' show QType;
import 'package:juango/pro.dart';
import 'package:juango/services.dart';
import 'package:juango/sf_icons.dart';
import 'package:juango/settings.dart';
import 'package:juango/sheets.dart';
import 'package:juango/store.dart';
import 'package:juango/study_flow.dart';
import 'package:juango/summary.dart';
import 'package:juango/theme.dart';
import 'package:juango/widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

const _shots = String.fromEnvironment('SHOTS');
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

void main() {
  setUpAll(() async {
    await setUpData();
    if (_shots.isNotEmpty) {
      await _loadFonts();
      Directory(_shots).createSync(recursive: true);
    }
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

    testWidgets('新手導覽（$label螢幕）', (t) async {
      await _open(t, size, onboarded: false);
      await t.shot('${tag}_welcome_intro');
      await t.settle(2400);
      await t.shot('${tag}_welcome_login');
      await t.tapText('先不登入');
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
      await t.tapText('內建字庫');
      await t.shot('${tag}_words_decks');
      await t.tapText('全部 10');
      await t.tapText('efficient');
      await t.shot('${tag}_word_detail');
      await t.back();
      await t.tapTab('我的');
      await t.shot('${tag}_tab_profile');
      await t.tapIcon(SFIcons.sliderHorizontal3);
      await t.shot('${tag}_settings');
      await t.tapText('每日提醒');
      await t.back();
      await t.tapText('發音與震動');
      expect(find.text('練習和探索時自動唸'), findsOneWidget);
      expect(find.text('打開單字詳情時自動唸'), findsOneWidget);
      await t.shot('${tag}_settings_sound');
      await t.back();
      await t.tapText('顯示內容');
      expect(find.text('顯示例句翻譯'), findsOneWidget);
      await t.shot('${tag}_settings_display');
      await t.back();
      await t.tapDone('完成');
      await _close(t);
    });

    testWidgets('設定：通知被關掉（$label螢幕）', (t) async {
      await _open(t, size);
      await t.tapTab('我的');
      await t.tapIcon(SFIcons.sliderHorizontal3);
      AppSettings.shared.update((x) => x.reminderOn = true);
      Reminders.denied.value = true;
      await t.settle();
      await t.scrollTo('每日提醒');
      expect(find.text('通知未開啟'), findsOneWidget);
      await t.shot('${tag}_settings_blocked');
      await t.tapText('每日提醒');
      expect(find.text('通知未開啟，收不到提醒。'), findsOneWidget);
      expect(find.text('開啟系統設定'), findsOneWidget);
      await t.shot('${tag}_settings_reminder_blocked');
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
      await reveal('重看新手導覽');
      expect(find.text('重看新手導覽？'), findsOneWidget);
      await t.shot('${tag}_settings_replay');
      await t.tapText('取消');
      expect(AppSettings.shared.onboarded, isTrue);
      await reveal('重看學習教學');
      expect(AppSettings.shared.studyRulesSeen, isFalse);
      expect(AppSettings.shared.exploreTipsDone, isFalse);
      await t.tapText('好');
      await t.shot('${tag}_settings_help');

      final words = AppStore.shared.words.length;
      await reveal('清除所有單字與紀錄');
      expect(find.textContaining('包含雲端和其他裝置'), findsOneWidget);
      await t.shot('${tag}_settings_wipe');
      await t.tapText('取消');
      expect(AppStore.shared.words.length, words);
      await reveal('重設所有學習進度');
      expect(find.textContaining('進度與紀錄歸零'), findsOneWidget);
      await t.tapText('取消');
      expect(AppStore.shared.logs, isNotEmpty);

      await reveal('重看新手導覽');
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

    testWidgets('字庫戰爭（$label螢幕）', (t) async {
      await _open(t, size);
      await t.tapText('字庫戰爭');
      await t.settle(1500);
      await t.shot('${tag}_wordwar');
      // 連不上伺服器時改離線練習，才能看到局內的畫面（只在小螢幕、要截圖時才跑；沒載 CJK 字型時過場字會溢出）
      if (label == '小' && _shots.isNotEmpty) {
        const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              pathChannel,
              (call) async => Directory.systemTemp.createTempSync('ww').path,
            );
        await t.tapText('開始離線模式');
        await t.settle(1500);
        await t.shot('${tag}_wordwar_run');
      }
      await _close(t);
      // 局內的計時器要等它跑完，不然測試結束時會有懸著的 Timer
      await t.pump(const Duration(seconds: 30));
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
      for (final section in ExamStore.sections) {
        await ExamStore.keep(ExamStore.all.first.year, section, 0, const {});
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
      expect(find.textContaining('做到一半，已答 1 題'), findsOneWidget);
      await t.tapText('文意選填');
      await t.shot('${tag}_exam_fill');
      await t.tapIcon(SFIcons.chevronLeft);
      await t.tapText('閱讀測驗');
      await t.shot('${tag}_exam_reading');
      await _close(t);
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
      Future<void> once(String name) async {
        if (seen.add(name)) await t.shot('${tag}_study_$name');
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
        message: '這些字的學習進度會一起刪除；每天的練習紀錄會保留。',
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
