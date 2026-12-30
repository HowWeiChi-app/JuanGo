// 和手機系統打交道的部分：念單字、每日提醒、震動。
// 全部包 try/catch：語音引擎或通知不能用時，App 其他功能照常。
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'models.dart';
import 'push.dart';
import 'settings.dart';
import 'store.dart';

class Speech {
  static final _tts = FlutterTts();
  static bool _ready = false;

  /// 字典縮寫念成完整的字："harm to sth" → "harm to something"
  static String spoken(String text) {
    var t = text;
    // 片語裡的 / 是「或」；句子裡的（km/h）不動
    if (t.split(' ').length <= 6 && !RegExp(r'\d').hasMatch(t)) {
      t = t.replaceAll(RegExp(r'(?<=\w)\s*/\s*(?=\w)'), ' or ');
    }
    t = t.replaceAll(RegExp(r'\s*(~|…|\.{3})\s*'), ' ');
    const words = [
      ("sb's", "somebody's"),
      ("sth's", "something's"),
      ('sb', 'somebody'),
      ('sth', 'something'),
      ('smb', 'somebody'),
      ('smth', 'something'),
      ('etc', 'et cetera'),
      ('e.g', 'for example'),
      ('i.e', 'that is'),
    ];
    for (final (short, long) in words) {
      t = t.replaceAll(
        RegExp('\\b${reEscape(short)}\\b\\.?', caseSensitive: false),
        long,
      );
    }
    return t;
  }

  static Future<void> say(String text, {double? rate}) async {
    if (text.isEmpty) return;
    try {
      if (!_ready) {
        await _tts.setLanguage('en-US');
        _ready = true;
      }
      await _tts.stop();
      await _tts.setSpeechRate(rate ?? AppSettings.shared.speechRate);
      await _tts.speak(spoken(text));
    } catch (e) {
      debugPrint('語音無法使用：$e');
    }
  }
}

class Feedback2 {
  static void light() {
    if (AppSettings.shared.haptics) HapticFeedback.lightImpact();
  }

  static void success() {
    if (AppSettings.shared.haptics) HapticFeedback.mediumImpact();
  }

  static void error() {
    if (AppSettings.shared.haptics) HapticFeedback.heavyImpact();
  }
}

class Reminders {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  /// 系統不讓 App 傳通知；設定頁用它提醒使用者
  static final denied = ValueNotifier(false);

  static AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  /// 只查狀態，不跳詢問。剛從系統設定開回權限時，順便把提醒排回去
  static Future<void> checkPermission() async {
    try {
      await _init();
      final ok = await _android?.areNotificationsEnabled();
      if (ok == null) return;
      final wasDenied = denied.value;
      denied.value = !ok;
      if (wasDenied && ok) await sync();
    } catch (e) {
      debugPrint('查不到通知權限：$e');
    }
  }

  /// 打開系統裡這個 App 的通知設定；打不開回傳 false
  static Future<bool> openSettings() async {
    try {
      await const MethodChannel('juango/system')
          .invokeMethod<void>('notificationSettings');
      return true;
    } catch (e) {
      debugPrint('打不開通知設定：$e');
      return false;
    }
  }

  static Future<void> _init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_notification'),
      ),
      onDidReceiveNotificationResponse: (r) => _tapped(r.payload),
    );
    _ready = true;
  }

  static void Function(Map<String, dynamic>)? _onAnnouncement;
  static void _tapped(String? payload) {
    final data = decodeAnnouncement(payload);
    if (data != null) _onAnnouncement?.call(data);
  }

  static const _announcements = AndroidNotificationChannel(
    'announcements',
    '公告',
    description: '新功能、活動與服務異動',
    importance: Importance.high,
  );

  /// 公告的通知頻道，和點了 App 自己顯示的公告要做什麼（push.dart）
  static Future<void> announcementChannel(
    void Function(Map<String, dynamic>) onTap,
  ) async {
    _onAnnouncement = onTap;
    await _init();
    await _android?.createNotificationChannel(_announcements);
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      _tapped(launch?.notificationResponse?.payload);
    }
  }

  /// App 開著時收到公告：系統不會顯示，自己顯示
  static Future<void> announce(Map<String, dynamic> data) async {
    final id = int.tryParse('${data['announcement']}');
    if (id == null) return;
    await _plugin.show(
      100000 + id, // 0–13 是每日提醒
      '${data['title'] ?? ''}',
      '${data['body'] ?? ''}',
      NotificationDetails(
        android: AndroidNotificationDetails(
          _announcements.id,
          _announcements.name,
          icon: '@mipmap/ic_notification',
          importance: Importance.high,
          priority: Priority.high,
          styleInformation: BigTextStyleInformation('${data['body'] ?? ''}'),
        ),
      ),
      payload: jsonEncode(data),
    );
  }

  /// 跳出系統的權限詢問（已經決定過就只查狀態）
  static Future<void> askPermission() async {
    try {
      await _init();
      final ok = await _android?.requestNotificationsPermission();
      if (ok != null) denied.value = !ok;
    } catch (e) {
      debugPrint('無法詢問通知權限：$e');
    }
  }

  /// 排未來兩週，每天一則。今天練過就不排今天，所以每次進背景都重排一次
  static Future<void> sync() async {
    try {
      await _init();
      for (var i = 0; i < 14; i++) {
        await _plugin.cancel(i);
      }
      final s = AppSettings.shared;
      if (!s.reminderOn || !s.onboarded) return; // 導覽做完才問系統的通知權限
      // 在前景才跳權限詢問；進背景時（例如剛跳去系統設定）只查狀態
      final state = WidgetsBinding.instance.lifecycleState;
      final allowed = state == null || state == AppLifecycleState.resumed
          ? await _android?.requestNotificationsPermission()
          : await _android?.areNotificationsEnabled();
      if (allowed != null) denied.value = !allowed;
      if (allowed == false) return;

      final store = AppStore.shared;
      final today = startOfDay(DateTime.now());
      final studiedToday =
          store.logs.isNotEmpty && !store.logs.last.date.isBefore(today);
      final dueDates = store.studyable
          .map((w) => w.dueDate)
          .whereType<DateTime>()
          .toList();
      for (var d = 0; d < 14; d++) {
        final day = addDays(today, d);
        final at = DateTime(
          day.year,
          day.month,
          day.day,
          s.reminderMinutes ~/ 60,
          s.reminderMinutes % 60,
        );
        if (d == 0 && (studiedToday || !at.isAfter(DateTime.now()))) continue;
        final end = addDays(day, 1);
        final due = dueDates.where((x) => x.isBefore(end)).length;
        await _plugin.zonedSchedule(
          d,
          '單字複習提醒',
          due > 0
              ? '今日有 $due 個單字到期，建議撥幾分鐘完成複習，以鞏固記憶。'
              : '建議撥幾分鐘複習今日到期的單字，以鞏固記憶。',
          // 算好的是絕對時間，所以用 UTC 表示就好，不必知道手機的時區名稱
          tz.TZDateTime.from(at.toUtc(), tz.UTC),
          const NotificationDetails(
            android: AndroidNotificationDetails(
              'daily',
              '每日提醒',
              icon: '@mipmap/ic_notification',
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (e) {
      debugPrint('提醒無法排程：$e');
    }
  }
}
