// App 設定：預設值和 iOS 版相同，改了就寫進 SharedPreferences。

import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'demo.dart';
import 'dictionary.dart';
import 'models.dart';
import 'services.dart';
import 'theme.dart';

/// 字體索引的順序版本，和 iOS 的 FontOrder.version 相同（main110）：
/// 舊順序是 系統、圓體、襯線、等寬、翩翩體，新順序是 系統、手札、襯線、等寬、圓體。
/// 備份沒有 fontStyleOrder 標記的索引都是舊的。
const fontStyleOrderVersion = 2;

/// 舊索引 → 新索引（對調 1 和 4，互逆）
int fontStyleFromOld(int old) {
  const map = [0, 4, 2, 3, 1];
  return old >= 0 && old < map.length ? map[old] : 0;
}

/// 考前倒數：把還沒學的大考單字平均分到剩下的日子，最後兩週只複習。
class ExamPlan {
  static const reviewDays = 14;
  static const names = ['學測', '分科測驗', '會考', '英檢', '多益'];

  ExamPlan._(
    this.name,
    this.top,
    this.daysLeft,
    this.remaining,
    this.perDay,
    this.capped,
  );
  final String name;
  final int top, daysLeft;

  /// 還沒學過（新字或還沒加入）的目標字
  final int remaining;

  /// 每天的新字：最後兩週或目標字都學過時是 0
  final int perDay;

  /// 每天要超過 100 個才學得完，已經用上限
  final bool capped;
  bool get reviewOnly => daysLeft <= reviewDays;

  /// 沒開倒數或考試日已過時回傳 null。[goal]：改算第 1 至幾級，不給就用設定裡的
  static ExamPlan? of(
    AppSettings s,
    Iterable<Word> words,
    int newToday, {
    int? goal,
  }) {
    if (!s.examOn) return null;
    final days =
        startOfDay(s.examDate).difference(startOfDay(DateTime.now())).inHours ~/
        24;
    if (days < 0) return null;
    final t = targets(goal ?? s.examTop);
    final learned = words
        .where((w) => !w.isNew && t.contains(w.term.toLowerCase()))
        .length;
    final remaining = max(0, t.length - learned);
    // 今天學的新字加回去，數字才不會越學越少
    final studyDays = days - reviewDays;
    final needed = studyDays > 0
        ? ((remaining + newToday) / studyDays).ceil()
        : 0;
    return ExamPlan._(
      s.examName,
      goal ?? s.examTop,
      days,
      remaining,
      min(100, needed),
      needed > 100,
    );
  }

  static (int, Set<String>)? _cache;
  static Set<String> targets(int top) {
    final c = _cache;
    if (c != null && c.$1 == top) return c.$2;
    final t = {
      for (var lv = 1; lv <= max(1, top); lv++)
        for (final e in Dict.entriesOfLevel('$lv')) e.w.toLowerCase(),
    };
    _cache = (top, t);
    return t;
  }

  /// 還沒加入的目標字：先簡單的級數，同一級裡打亂
  List<DictEntry> pool(Set<String> have) => [
    for (var lv = 1; lv <= max(1, top); lv++)
      ...(Dict.entriesOfLevel('$lv')
          .where((e) => !have.contains(e.w.toLowerCase()))
          .toList()
        ..shuffle()),
  ];

  /// 還沒選日期前先用明年 1 月 20 日，大約是學測的時間
  static DateTime defaultDate() {
    final now = DateTime.now();
    final d = DateTime(now.year, 1, 20);
    return d.isAfter(now) ? d : DateTime(now.year + 1, 1, 20);
  }
}

class AppSettings extends ChangeNotifier {
  AppSettings._();
  static final shared = AppSettings._();

  SharedPreferences? _p;

  /// 看過開場動畫和登入頁（welcome.dart）
  bool welcomed = false;
  bool onboarded = false,
      reminderOn = false,
      reminderAsked = false,
      muted = false;
  bool
  showTranslation = true,
  haptics = true,
  aiTranslate = true,
  cloudAI = false,
      // 雲端 AI 同意視窗已經問過（iOS 的 @AppStorage("cloudAIAsked")）：只存在這支手機，不進備份、不跟著登出清掉
      cloudAIAsked =
      false,
  exploreTipsDone = false,
  studyRulesSeen = false;

  /// 查意思優先用哪個：'cloud' 雲端 AI、'device' 離線翻譯；空的＝雲端 AI。只記在這支手機（iOS 的 aiFirst）
  String aiFirst = '';

  /// 字庫「全部」的排序（WordSort 的名稱）和收合起來的清單，只記在這支手機
  String wordSort = 'byList';

  /// 按過「不用」合併的重複字（duplicates.dart），不再提示
  List<String> dismissedDuplicates = [];

  /// 分享代碼上次選的期限（小時）
  int shareHours = 72;
  Set<String> closedLists = {};
  bool listShowMeaning = true, detailAutoSpeak = false, exploreShowIPA = true;

  /// 18 題程度測驗有做完才是 true；線上對戰要先做完
  bool levelTested = false;

  /// 伺服器要這個人重新做程度測驗（排位賽）；新的程度送出後清掉
  bool levelRetest = false;
  String language = 'zh-Hant', level = '3', themeID = 'phoenix';

  /// 單字程度已經算到哪個學年（8 月 1 日換學年，記西元年）；0＝還沒記過。跟著備份走，兩支手機才不會各升一次
  int levelYear = 0;

  static int schoolYear(DateTime now) =>
      now.month >= 8 ? now.year : now.year - 1;

  /// 每年 8 月初單字程度自動提高一級，最高第 6 級。真的有提高才回傳新的程度。iOS 的在 Core.swift，兩邊要一起改
  String? raiseLevelForNewYear([DateTime? now]) {
    final year = schoolYear(now ?? DateTime.now()), last = levelYear;
    if (!onboarded || year <= last) return null;
    final i = examLevels.indexOf(level);
    final raise = last > 0 && i >= 0 && i < examLevels.length - 1;
    update((s) {
      s.levelYear = year;
      if (raise) {
        s.level = examLevels[min(examLevels.length - 1, i + year - last)];
      }
    });
    return raise ? level : null;
  }

  int dailyGoal = 10,
      reminderMinutes = 20 * 60,
      appearance = 0,
      fontStyle = 0,
      practiceLimit = 20;
  double speechRate = 0.45;

  /// 本輪設定：上次開始練習時選的（只記在這支手機）。題型存 QType 的名稱
  bool practiceManual = false, practiceListening = false;
  List<String> practiceTypes = const ['flashcard'];

  // 考前倒數：開著的時候，每天的新字數由考試日期算出來（ExamPlan），不看 dailyGoal
  bool examOn = false;
  String examName = '學測';
  DateTime examDate = ExamPlan.defaultDate();
  int examTop = 6; // 要學完的大考最高級數（2、4 或 6）

  /// 倒數算出的今日目標，由主頁設定；沒開倒數時是 null
  int? examGoal;

  /// 今天要學的新字數
  int get goal => examGoal ?? dailyGoal;

  Future<void> load() async {
    final p = _p = await SharedPreferences.getInstance();
    onboarded = p.getBool('onboarded') ?? false;
    welcomed = p.getBool('welcomed') ?? false;
    levelTested = p.getBool('levelTested') ?? false;
    levelRetest = p.getBool('levelRetest') ?? false;
    // 通知預設開啟（新安裝）。已經用過的人維持原狀，另外問一次（main.dart 的 _askReminders）
    reminderOn = p.getBool('reminderOn') ?? !(p.getBool('onboarded') ?? false);
    reminderAsked = p.getBool('reminderAsked') ?? false;
    muted = p.getBool('muted') ?? false;
    showTranslation = p.getBool('showTranslation') ?? true;
    haptics = p.getBool('haptics') ?? true;
    aiTranslate = p.getBool('aiTranslate') ?? true;
    cloudAI = p.getBool('cloudAI') ?? false;
    aiFirst = p.getString('aiFirst') ?? '';
    cloudAIAsked = p.getBool('cloudAIAsked') ?? false;
    exploreTipsDone = p.getBool('exploreTipsDone') ?? false;
    studyRulesSeen = p.getBool('studyRulesSeen') ?? false;
    wordSort = p.getString('wordSort') ?? 'byList';
    dismissedDuplicates = p.getStringList('dismissedDuplicates') ?? [];
    closedLists = {...?p.getStringList('closedLists')};
    listShowMeaning = p.getBool('listShowMeaning') ?? true;
    detailAutoSpeak = p.getBool('detailAutoSpeak') ?? false;
    exploreShowIPA = p.getBool('exploreShowIPA') ?? true;
    language = p.getString('language') ?? 'zh-Hant';
    level = p.getString('level') ?? '3';
    levelYear = p.getInt('levelYear') ?? 0;
    themeID = p.getString('themeID') ?? 'phoenix';
    dailyGoal = p.getInt('dailyGoal') ?? 10;
    reminderMinutes = p.getInt('reminderMinutes') ?? 20 * 60;
    shareHours = p.getInt('shareHours') ?? 72;
    appearance = p.getInt('appearance') ?? 0;
    // 字體順序改過一次（同 iOS 的 FontOrder）：只在第一次讀取時轉換舊索引
    if (p.getBool('fontOrderV2') != true) {
      final old = p.getInt('fontStyle');
      if (old != null) p.setInt('fontStyle', fontStyleFromOld(old));
      p.setBool('fontOrderV2', true);
    }
    fontStyle = p.getInt('fontStyle') ?? 0;
    practiceLimit = p.getInt('practiceLimit') ?? 20;
    practiceManual = p.getBool('practiceManual') ?? false;
    practiceListening = p.getBool('practiceListening') ?? false;
    practiceTypes = p.getStringList('practiceTypes') ?? const ['flashcard'];
    speechRate = p.getDouble('speechRate') ?? 0.45;
    examOn = p.getBool('examOn') ?? false;
    examName = p.getString('examName') ?? '學測';
    final stamp = p.getDouble('examDate') ?? 0;
    examDate = stamp > 0
        ? DateTime.fromMillisecondsSinceEpoch((stamp * 1000).round())
        : ExamPlan.defaultDate();
    examTop = p.getInt('examTop') ?? 6;
    if (demoOn) {
      onboarded = true;
      exploreTipsDone = true;
      muted = true;
      appearance = 1;
    }
  }

  /// 改設定的共用寫法：s.update((s) => s.level = '4')
  void update(void Function(AppSettings s) change) {
    final reminderBefore = '$reminderOn|$reminderMinutes';
    change(this);
    _save();
    notifyListeners();
    if (reminderBefore != '$reminderOn|$reminderMinutes') Reminders.sync();
  }

  void _save() {
    final p = _p;
    if (p == null) return;
    p.setBool('onboarded', onboarded);
    p.setBool('welcomed', welcomed);
    p.setBool('levelTested', levelTested);
    p.setBool('levelRetest', levelRetest);
    p.setBool('reminderOn', reminderOn);
    p.setBool('reminderAsked', reminderAsked);
    p.setBool('muted', muted);
    p.setBool('showTranslation', showTranslation);
    p.setBool('haptics', haptics);
    p.setBool('aiTranslate', aiTranslate);
    p.setBool('cloudAI', cloudAI);
    p.setString('aiFirst', aiFirst);
    p.setBool('cloudAIAsked', cloudAIAsked);
    p.setBool('exploreTipsDone', exploreTipsDone);
    p.setBool('studyRulesSeen', studyRulesSeen);
    p.setString('wordSort', wordSort);
    p.setStringList('dismissedDuplicates', dismissedDuplicates);
    p.setStringList('closedLists', closedLists.toList());
    p.setBool('listShowMeaning', listShowMeaning);
    p.setBool('detailAutoSpeak', detailAutoSpeak);
    p.setBool('exploreShowIPA', exploreShowIPA);
    p.setString('language', language);
    p.setString('level', level);
    p.setInt('levelYear', levelYear);
    p.setString('themeID', themeID);
    p.setInt('dailyGoal', dailyGoal);
    p.setInt('reminderMinutes', reminderMinutes);
    p.setInt('shareHours', shareHours);
    p.setInt('appearance', appearance);
    p.setInt('fontStyle', fontStyle);
    p.setInt('practiceLimit', practiceLimit);
    p.setBool('practiceManual', practiceManual);
    p.setBool('practiceListening', practiceListening);
    p.setStringList('practiceTypes', practiceTypes);
    p.setDouble('speechRate', speechRate);
    p.setBool('examOn', examOn);
    p.setString('examName', examName);
    p.setDouble('examDate', examDate.millisecondsSinceEpoch / 1000);
    p.setInt('examTop', examTop);
  }

  /// 「自動唸單字」：設定頁和探索頁的喇叭是同一個開關
  bool get autoSpeak => !muted;

  /// 單字詳情也跟著靜音：探索頁關掉喇叭後，打開詳情不會又念出來
  bool get detailSpeaks => autoSpeak && detailAutoSpeak;

  AppTheme get theme => AppTheme.all.firstWhere(
    (t) => t.id == themeID,
    orElse: () => AppTheme.all.first,
  );

  ThemeMode get themeMode => const [
    ThemeMode.system,
    ThemeMode.light,
    ThemeMode.dark,
  ][appearance.clamp(0, 2)];

  /// 字體選項照 iOS 的順序（main110）：0 系統、1 手札（小賴 Xiaolai）、2 襯線、3 等寬、4 圓體（Huninn 粉圓）。
  /// 手札的英文字用 Patrick Hand（小賴只有中文字形）
  List<String>? get fontFallback =>
      fontStyle == 1 ? const ['PatrickHand'] : null;

  String? get fontFamily => switch (fontStyle) {
    1 => 'Xiaolai',
    2 => 'serif',
    3 => 'monospace',
    4 => 'Huninn',
    _ => null,
  };

  String get reminderText =>
      '${reminderMinutes ~/ 60}:${(reminderMinutes % 60).toString().padLeft(2, '0')}';

  /// 登出：帳號的設定都回到預設值（雲端還有一份，登入後拿回來）。
  /// 新手導覽不用再做一次，所以 onboarded 留著
  void resetAccount() => update((s) {
    final d = AppSettings._();
    s
      ..levelTested = false
      ..levelRetest = false
      ..muted = d.muted
      ..showTranslation = d.showTranslation
      ..haptics = d.haptics
      ..aiTranslate = d.aiTranslate
      ..aiFirst = d.aiFirst
      ..exploreTipsDone = d.exploreTipsDone
      ..studyRulesSeen = d.studyRulesSeen
      ..listShowMeaning = d.listShowMeaning
      ..detailAutoSpeak = d.detailAutoSpeak
      ..exploreShowIPA = d.exploreShowIPA
      ..language = d.language
      ..level = d.level
      ..levelYear = 0
      ..themeID = d.themeID
      ..dailyGoal = d.dailyGoal
      ..reminderMinutes = d.reminderMinutes
      ..appearance = d.appearance
      ..fontStyle = d.fontStyle
      ..practiceLimit = d.practiceLimit
      ..practiceManual = d.practiceManual
      ..practiceListening = d.practiceListening
      ..practiceTypes = d.practiceTypes
      ..speechRate = d.speechRate
      ..examOn = d.examOn
      ..examName = d.examName
      ..examDate = d.examDate
      ..examTop = d.examTop;
  });

  // 備份檔裡的設定（欄位和 iOS 版相同）；登入後第一次同步會套用雲端上的這一份
  Map<String, Object> get backupValues => {
    'levelTested': levelTested,
    'language': language,
    'practiceLimit': practiceLimit,
    'exploreTipsDone': exploreTipsDone,
    'studyRulesSeen': studyRulesSeen,
    'level': level,
    'levelYear': levelYear,
    'dailyGoal': dailyGoal,
    'reminderOn': reminderOn,
    'reminderMinutes': reminderMinutes,
    'appearance': appearance,
    'fontStyle': fontStyle,
    'fontStyleOrder': fontStyleOrderVersion,
    'themeID': themeID,
    'muted': muted,
    'showTranslation': showTranslation,
    'haptics': haptics,
    'aiTranslate': aiTranslate,
    'speechRate': speechRate,
    'listShowMeaning': listShowMeaning,
    'detailAutoSpeak': detailAutoSpeak,
    'exploreShowIPA': exploreShowIPA,
    'examOn': examOn,
    'examName': examName,
    'examDate': examDate.millisecondsSinceEpoch / 1000,
    'examTop': examTop,
  };

  void applyBackup(Map<String, dynamic> m) => update((s) {
    T? v<T>(String k) => m[k] is T ? m[k] as T : null;
    s.level = v<String>('level') ?? s.level;
    final year = v<int>('levelYear') ?? 0;
    if (year > 0) s.levelYear = year;
    if (v<bool>('levelTested') == true) s.levelTested = true;
    s.language = v<String>('language') ?? s.language;
    s.practiceLimit = v<int>('practiceLimit') ?? s.practiceLimit;
    // 和 iOS 相同：備份裡是 true 才套用，舊備份不會把已經看過的導覽打開回去
    if (v<bool>('exploreTipsDone') == true) s.exploreTipsDone = true;
    if (v<bool>('studyRulesSeen') == true) s.studyRulesSeen = true;
    s.dailyGoal = v<int>('dailyGoal') ?? s.dailyGoal;
    s.reminderMinutes = v<int>('reminderMinutes') ?? s.reminderMinutes;
    s.reminderOn = v<bool>('reminderOn') ?? s.reminderOn;
    s.appearance = v<int>('appearance') ?? s.appearance;
    // 沒有 fontStyleOrder 標記的備份（或雲端副本）是舊順序，要轉換索引
    final font = v<int>('fontStyle');
    if (font != null) {
      s.fontStyle = v<int>('fontStyleOrder') == fontStyleOrderVersion
          ? font
          : fontStyleFromOld(font);
    }
    s.themeID = v<String>('themeID') ?? s.themeID;
    s.muted = v<bool>('muted') ?? s.muted;
    s.showTranslation = v<bool>('showTranslation') ?? s.showTranslation;
    s.haptics = v<bool>('haptics') ?? s.haptics;
    s.aiTranslate = v<bool>('aiTranslate') ?? s.aiTranslate;
    s.speechRate = v<num>('speechRate')?.toDouble() ?? s.speechRate;
    s.listShowMeaning = v<bool>('listShowMeaning') ?? s.listShowMeaning;
    s.detailAutoSpeak = v<bool>('detailAutoSpeak') ?? s.detailAutoSpeak;
    s.exploreShowIPA = v<bool>('exploreShowIPA') ?? s.exploreShowIPA;
    s.examOn = v<bool>('examOn') ?? s.examOn;
    s.examName = v<String>('examName') ?? s.examName;
    final stamp = v<num>('examDate');
    if (stamp != null && stamp > 0) {
      s.examDate = DateTime.fromMillisecondsSinceEpoch((stamp * 1000).round());
    }
    s.examTop = v<int>('examTop') ?? s.examTop;
  });
}
