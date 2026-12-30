// 對戰規則的線上資源包（伺服器 battle_rules()，和 iOS 版 BattleBalance.swift 同一份）：
// 開 App 時下載、存在本機；沒下載過或失敗就用內建值。計分在伺服器，這裡只管畫面顯示的數字。
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud.dart';

class BattleRules {
  const BattleRules({
    this.rounds = 10,
    this.roundMs = 10000,
    this.start = 10,
    this.grow = 20,
    this.growS = 10,
  });

  /// 欄位不對就丟例外，留著舊的規則
  factory BattleRules.fromJson(Map<String, dynamic> j) {
    final m = j['match'] as Map<String, dynamic>;
    return BattleRules(
      rounds: (j['rounds'] as num).toInt(),
      roundMs: (j['round_ms'] as num).toInt(),
      start: (m['start'] as num).toInt(),
      grow: (m['grow'] as num).toInt(),
      growS: (m['grow_s'] as num).toInt(),
    );
  }

  final int rounds, roundMs;

  /// 配對的積分範圍：從 ±start 開始，每秒放寬 grow，growS 秒後不再顯示範圍
  final int start, grow, growS;

  static const _key = 'battleRules';
  static BattleRules current = const BattleRules();

  static Future<void> refresh() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final saved = prefs.getString(_key);
      if (saved != null) {
        current = BattleRules.fromJson(
          jsonDecode(saved) as Map<String, dynamic>,
        );
      }
    } catch (e) {
      debugPrint('對戰規則：$e');
    }
    try {
      final j = await Cloud.shared.rpc(
        'battle_rules',
        const {},
        const Duration(seconds: 10),
      );
      current = BattleRules.fromJson(j as Map<String, dynamic>);
      await prefs.setString(_key, jsonEncode(j));
    } catch (_) {
      // 離線或伺服器忙：下次再試
    }
  }
}
