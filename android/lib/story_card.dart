// 分享到限時動態的圖（360×640，輸出 1080×1920）：成就圖和好友代碼圖共用同一張底，
// 內容寫在攤開的卷軸上。iOS 的在 StoryCard.swift，位置和顏色兩邊要一樣。
// 底是 App 原本的紙紋，不加光芒、彩紙（使用者 2026-12-22 嫌醜）。
// Instagram 會蓋住上面約 250、下面約 340（1920 裡），文字都放在中間。

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'badges.dart';
import 'friends.dart' show paintQr;
import 'ink.dart';
import 'models.dart';
import 'settings.dart';
import 'theme.dart';

const _ink = Color(0xFF2B2024);

class StoryCard extends StatelessWidget {
  const StoryCard({super.key, required this.child});
  static const panel = Key('achievement-panel');

  /// 卷軸上的內容
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // 一律用淺色配色；圖的大小固定，字不跟著系統字級放大
    final p = Palette.forTheme(AppSettings.shared.theme, false);
    return MediaQuery.withNoTextScaling(
      child: Theme(
        data: buildTheme(Brightness.light),
        child: SizedBox(
          width: 360,
          height: 640,
          child: PaperBackground(
            child: DefaultTextStyle.merge(
              style: const TextStyle(height: 1.2),
              child: Padding(
                padding: const EdgeInsets.only(top: 52),
                child: Column(
                  children: [
                    Text(
                      '捲字 JuanGo',
                      style: ts(22, w: w7, c: p.accent),
                    ),
                    Expanded(
                      child: Center(
                        child: CustomPaint(
                          key: panel,
                          painter: const _Scroll(),
                          child: Container(
                            width: 312,
                            padding: const EdgeInsets.fromLTRB(30, 42, 30, 42),
                            child: child,
                          ),
                        ),
                      ),
                    ),
                    Text(
                      '@HowWeiChi',
                      style: ts(13, w: w6, c: p.sec),
                    ),
                    const SizedBox(height: 74),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Paint _pen(double w) => Paint()
  ..color = _ink
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeJoin = StrokeJoin.round
  ..strokeCap = StrokeCap.round;

/// 攤開的卷軸：上下各一根軸，中間是紙
class _Scroll extends CustomPainter {
  const _Scroll();

  @override
  void paint(Canvas canvas, Size size) {
    final paper = Rect.fromLTRB(14, 14, size.width - 14, size.height - 14);
    final rods = [
      for (final y in [0.0, size.height - 28])
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, y, size.width, 28),
          const Radius.circular(14),
        ),
    ];
    final shadow = Paint()..color = _ink;
    canvas
      ..save()
      ..translate(4, 5)
      ..drawRect(paper.inflate(1.5), shadow);
    for (final r in rods) {
      canvas.drawRRect(r.inflate(1.5), shadow);
    }
    canvas
      ..restore()
      ..drawRect(paper, Paint()..color = const Color(0xFFFFF8EA))
      // 紙靠近軸的地方暗一點，看起來是捲進去的
      ..drawRect(
        Rect.fromLTRB(paper.left, 28, paper.right, 35),
        Paint()..color = const Color(0xFFF1E2C6),
      )
      ..drawRect(paper, _pen(3));
    for (final r in rods) {
      canvas
        ..drawRRect(r, Paint()..color = const Color(0xFFF0DAB2))
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(r.left + 24, r.top + 6, r.right - 24, r.top + 10),
            const Radius.circular(2),
          ),
          Paint()..color = const Color(0xFFFFF0D2),
        )
        ..drawRRect(r, _pen(3))
        ..drawLine(
          Offset(r.left + 14, r.top + 1),
          Offset(r.left + 14, r.bottom - 1),
          _pen(2.4),
        )
        ..drawLine(
          Offset(r.right - 14, r.top + 1),
          Offset(r.right - 14, r.bottom - 1),
          _pen(2.4),
        );
    }
  }

  @override
  bool shouldRepaint(_Scroll old) => false;
}

/// 連續天數（中斷時改放學過的單字）和等級最高的四枚徽章
class AchievementCard extends StatelessWidget {
  const AchievementCard(this.stats, {super.key});
  final Stats stats;
  static const panel = StoryCard.panel;

  @override
  Widget build(BuildContext context) {
    final p = Palette.forTheme(AppSettings.shared.theme, false);
    final best = BadgeKind.best(4, stats);
    final on = stats.streak > 0;
    return StoryCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            on ? '連續學習' : '學過單字',
            style: ts(17, w: w7, c: _ink),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '${on ? stats.streak : stats.learnedTotal}',
                  style: ts(76, w: w7, c: p.accent).copyWith(height: 1.05),
                ),
                const SizedBox(width: 6),
                Text(
                  on ? '天' : '個',
                  style: ts(26, w: w7, c: _ink),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const CustomPaint(size: Size(252, 2), painter: _Dashes()),
          const SizedBox(height: 14),
          for (var row = 0; row < 2; row++) ...[
            if (row > 0) const SizedBox(height: 12),
            Row(
              children: [
                for (final k in best.skip(row * 2).take(2))
                  Expanded(child: _medal(k)),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _medal(BadgeKind k) {
    final v = k.value(stats);
    return Column(
      children: [
        MedalCoin(kind: k, tier: k.earned(v), size: 74),
        const SizedBox(height: 2),
        Text(
          k.title,
          style: ts(14, w: w7, c: _ink),
        ),
        Text(
          '$v ${k.unit}',
          style: ts(13, w: w6, c: _ink.withValues(alpha: .65)),
        ),
      ],
    );
  }
}

/// 好友代碼（或房間代碼）：QR code、代碼、說明
class InviteCard extends StatelessWidget {
  const InviteCard({
    super.key,
    required this.title,
    required this.code,
    required this.link,
    required this.hint,
  });
  final String title, code, link, hint;

  @override
  Widget build(BuildContext context) {
    final p = Palette.forTheme(AppSettings.shared.theme, false);
    return StoryCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: ts(32, w: w7, c: p.accent),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: ShapeDecoration(
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: _ink, width: 3),
              ),
            ),
            child: CustomPaint(
              size: const Size.square(184),
              painter: _Qr(link, p.accent),
            ),
          ),
          const SizedBox(height: 14),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              code,
              // 代碼固定用等寬字，不跟著 App 的字體設定
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 32,
                fontWeight: FontWeight.w700,
                letterSpacing: 2,
                color: _ink,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            hint,
            textAlign: TextAlign.center,
            style: ts(14, w: w6, c: _ink.withValues(alpha: .65)),
          ),
        ],
      ),
    );
  }
}

class _Qr extends CustomPainter {
  const _Qr(this.data, this.accent);
  final String data;
  final Color accent;
  @override
  void paint(Canvas canvas, Size size) =>
      paintQr(canvas, data, Offset.zero & size, accent);
  @override
  bool shouldRepaint(_Qr old) => old.data != data || old.accent != accent;
}

/// 手撕票根那種虛線
class _Dashes extends CustomPainter {
  const _Dashes();
  @override
  void paint(Canvas canvas, Size size) {
    for (var x = 2.0; x < size.width - 4; x += 12) {
      canvas.drawLine(
        Offset(x, size.height / 2),
        Offset(x + 5, size.height / 2),
        _pen(2.4)..color = _ink.withValues(alpha: .35),
      );
    }
  }

  @override
  bool shouldRepaint(_Dashes old) => false;
}

/// 把 360×640 的圖畫成 1080×1920 的 PNG，存在暫存資料夾
Future<File> renderStory(BuildContext context, Widget card, String name) async {
  final key = GlobalKey();
  // 圖要真的排版、繪製過才能輸出：放在畫面外畫一次就拿掉
  final entry = OverlayEntry(
    builder: (_) => Positioned(
      left: -4000,
      top: 0,
      child: ExcludeSemantics(
        child: Material(
          child: RepaintBoundary(key: key, child: card),
        ),
      ),
    ),
  );
  Overlay.of(context, rootOverlay: true).insert(entry);
  try {
    // 字體第一次用到要等它載入
    await Future<void>.delayed(const Duration(milliseconds: 250));
    await WidgetsBinding.instance.endOfFrame;
    final box =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await box.toImage(pixelRatio: 3);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    final f = File('${(await getTemporaryDirectory()).path}/$name.png');
    await f.writeAsBytes(data!.buffer.asUint8List(), flush: true);
    return f;
  } finally {
    entry.remove();
  }
}
