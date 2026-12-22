import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'badges.dart';
import 'friends.dart';
import 'ink.dart';
import 'models.dart';
import 'settings.dart';
import 'theme.dart';
import 'widgets.dart';

bool _busy = false;

/// 按一下就把成就圖送進 Instagram 限動的編輯畫面，不經過預覽或存圖（iOS 的 shareAchievementToStory）
Future<void> shareAchievementToStory(BuildContext context, Stats stats) async {
  if (_busy) return;
  _busy = true;
  final key = GlobalKey();
  // 圖要真的排版、繪製過才能輸出：放在畫面外畫一次就拿掉
  final entry = OverlayEntry(
    builder: (_) => Positioned(
      left: -4000,
      top: 0,
      child: ExcludeSemantics(
        child: Material(
          child: RepaintBoundary(key: key, child: AchievementCard(stats)),
        ),
      ),
    ),
  );
  try {
    Overlay.of(context, rootOverlay: true).insert(entry);
    // 火焰是 SVG，晚一點才畫得出來
    await Future<void>.delayed(const Duration(milliseconds: 250));
    await WidgetsBinding.instance.endOfFrame;
    final box =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await box.toImage(pixelRatio: 3); // 1080×1920
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    final f = File(
      '${(await getTemporaryDirectory()).path}/juango-achievement.png',
    );
    await f.writeAsBytes(data!.buffer.asUint8List(), flush: true);
    if (context.mounted) await sendToStory(context, f);
  } catch (_) {
    if (context.mounted) await showAlert(context, '無法分享');
  } finally {
    entry.remove();
    _busy = false;
  }
}

/// 360×640 的成就圖：連續天數和等級最高的四枚徽章，一律用淺色配色。上下留白給限動自己的介面。
class AchievementCard extends StatelessWidget {
  const AchievementCard(this.stats, {super.key});
  final Stats stats;
  static const panel = Key('achievement-panel');

  @override
  Widget build(BuildContext context) {
    final p = Palette.forTheme(AppSettings.shared.theme, false);
    final best = BadgeKind.best(4, stats);
    final ink = p.ink.withValues(alpha: .88);
    TextStyle on(double size) => ts(size, w: w7, c: p.onAccent);
    return MediaQuery.withNoTextScaling(
      // 圖的大小固定，字不跟著系統字級放大
      child: Theme(
        data: buildTheme(Brightness.light),
        child: Container(
          width: 360,
          height: 640,
          color: p.accent,
          child: Column(
            children: [
              const SizedBox(height: 72),
              Text('捲字 JuanGo', style: on(17)),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text('${stats.streak}', style: on(84)),
                  const SizedBox(width: 8),
                  Text('天', style: on(30)),
                ],
              ),
              Text('連續學習', style: on(24)),
              const SizedBox(height: 26),
              Container(
                key: panel,
                margin: const EdgeInsets.symmetric(horizontal: 30),
                padding: const EdgeInsets.symmetric(vertical: 18),
                decoration: ShapeDecoration(
                  color: p.card,
                  shape: inkShape(Radii.section, outline: ink, width: 3),
                  shadows: [BoxShadow(color: ink, offset: const Offset(4, 5))],
                ),
                child: Column(
                  children: [
                    for (var row = 0; row < 2; row++) ...[
                      if (row > 0) const SizedBox(height: 20),
                      Row(
                        children: [
                          for (final k in best.skip(row * 2).take(2))
                            Expanded(child: _medal(p, k)),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _medal(Palette p, BadgeKind k) {
    final v = k.value(stats);
    return Column(
      children: [
        MedalCoin(kind: k, tier: k.earned(v), size: 80),
        const SizedBox(height: 4),
        Text(
          k.title,
          style: ts(14, w: w6, c: p.ink),
        ),
        Text(
          '$v',
          style: ts(17, w: w7, c: p.ink),
        ),
      ],
    );
  }
}
