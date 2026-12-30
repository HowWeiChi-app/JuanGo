// 推播公告（supabase/46_推播公告.sql）：願意收的手機把裝置代碼登記到伺服器，關掉就刪除。規則和 iOS 的 Push.swift 一致。
// 沒有 android/google-services.json 時（tool/產生Android專案.sh 第 11 段）編出來的 App 沒有推播，設定裡也不顯示。

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'cloud.dart';
import 'dev_log.dart';
import 'services.dart';
import 'widgets.dart';
import 'word_quota.dart';
import 'word_report.dart' show appBuild, appVersion;

class Push extends ChangeNotifier {
  Push._();
  static final shared = Push._();

  /// 這份 App 有沒有推播設定
  bool available = false;

  /// 使用者選的；null 是還沒選過，跟著系統的通知權限走。只屬於這支手機，不跟著帳號設定同步
  bool? _choice;
  bool get on => _choice ?? !Reminders.denied.value;

  /// 導覽裡的開關：還沒選過就當作要
  bool get wanted => _choice ?? true;

  String? _token, _package;

  /// 上次登記成功的「代碼|帳號|版本|日期」：同一天不重複登記，換帳號、更新 App 要重新登記
  String? _sent;
  Future<void> _working = Future.value();

  /// 資料都載入後叫一次
  Future<void> start() async {
    if (!Platform.isAndroid) return;
    try {
      await Firebase.initializeApp();
    } catch (_) {
      return; // 沒有推播設定
    }
    try {
      final p = await SharedPreferences.getInstance();
      _choice = p.getBool('announceOn');
      _sent = p.getString('pushSent');
      _package = await const MethodChannel('juango/system')
          .invokeMethod<String>('package');
      available = true;
      await Reminders.announcementChannel((data) => _open(data));
      final m = FirebaseMessaging.instance;
      m.onTokenRefresh.listen((t) {
        _token = t;
        sync();
      });
      // App 開著的時候系統不會顯示，要自己顯示
      FirebaseMessaging.onMessage.listen((x) => Reminders.announce(x.data));
      FirebaseMessaging.onMessageOpenedApp.listen((x) => _open(x.data));
      final first = await m.getInitialMessage();
      if (first != null) _open(first.data);
      String? user = Cloud.shared.session?.userId;
      Cloud.shared.addListener(() {
        final now = Cloud.shared.session?.userId;
        if (now == user) return;
        user = now;
        sync();
      });
      Reminders.denied.addListener(() {
        notifyListeners();
        unawaited(refresh());
      });
      AppLifecycleListener(
        onResume: () =>
            unawaited(Reminders.checkPermission().then((_) => refresh())),
      );
      await Reminders.checkPermission();
      await refresh();
      notifyListeners();
    } catch (e) {
      DevLog.add('push', '無法啟動：$e');
    }
  }

  /// 開關：第一次打開時才會跳出系統的權限詢問
  Future<void> set(bool value) async {
    _choice = value;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setBool('announceOn', value);
    if (value) await Reminders.askPermission();
    await refresh();
  }

  Future<void> refresh() async {
    if (!available) return;
    try {
      if (on && !Reminders.denied.value) {
        _token ??= await FirebaseMessaging.instance.getToken();
      }
    } catch (e) {
      DevLog.add('push', '拿不到裝置代碼：$e'); // 沒有 Google Play 服務、沒有網路
    }
    sync();
  }

  /// 一次一個，登記和取消才不會先後顛倒
  void sync() => _working = _working.then((_) => _sync());

  Future<void> _sync() async {
    final p = await SharedPreferences.getInstance();
    try {
      if (on) {
        final token = _token;
        if (token == null || Reminders.denied.value) return;
        final day = DateTime.now().toIso8601String().substring(0, 10);
        const version = '$appVersion ($appBuild)'; // 後台可以只發給某些版本
        final key =
            '$token|${Cloud.shared.session?.userId ?? ''}|$version|$day';
        if (key == _sent) return;
        await Cloud.shared.push('juango_push_register', {
          'p_token': token,
          'p_platform': 'android',
          'p_bundle': _package,
          'p_version': version,
        });
        _sent = key;
        await p.setString('pushSent', key);
      } else if (_sent case final old?) {
        await Cloud.shared.push('juango_push_unregister', {
          'p_token': old.split('|').first,
        });
        _sent = null;
        await p.remove('pushSent');
      }
    } catch (e) {
      DevLog.add('push', '登記失敗：$e'); // 下次打開 App 再試
    }
  }

  /// 點了公告通知：顯示全文
  void _open(Map<String, dynamic> data) {
    if (data['announcement'] == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = appNavigator.currentContext;
      if (c != null) showAnnouncement(c, data);
    });
    WidgetsBinding.instance.scheduleFrame();
  }
}

/// 公告全文；有網頁連結時多一顆「查看」
Future<void> showAnnouncement(BuildContext c, Map<String, dynamic> data) {
  final url = Uri.tryParse('${data['url'] ?? ''}');
  final link = url != null && url.scheme == 'https' ? url : null;
  return showAlert(
    c,
    '${data['title'] ?? ''}',
    message: '${data['body'] ?? ''}',
    actions: link == null
        ? const [AlertAction('好', bold: true)]
        : [
            const AlertAction('關閉'),
            AlertAction(
              '查看',
              bold: true,
              onTap: () => unawaited(
                launchUrl(link, mode: LaunchMode.externalApplication),
              ),
            ),
          ],
  );
}

/// 本機通知帶的資料
Map<String, dynamic>? decodeAnnouncement(String? payload) {
  if (payload == null || !payload.startsWith('{')) return null;
  try {
    return jsonDecode(payload) as Map<String, dynamic>;
  } catch (_) {
    return null;
  }
}
