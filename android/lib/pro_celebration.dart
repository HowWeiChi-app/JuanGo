// 付費完成、拿到活動徽章的慶祝畫面：徽章用不同的動作登場、彩帶從徽章噴出來，再一項項列出解鎖的功能。
// 底色就是 App 原本的，不另外加背景（使用者 2026-12-22：加了光芒、星星會醜）。
// iOS 的在 ProCelebration.swift，時間、數量、顏色和文字兩邊要一起改。

import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'badges.dart';
import 'ink.dart';
import 'models.dart';
import 'services.dart' show Feedback2;
import 'sf_icons.dart';
import 'theme.dart';
import 'widgets.dart';

enum ProPurchaseKind { juango, gos, pass180, mars, event }

/// 剛買成功的東西，或剛拿到的活動徽章
class ProPurchase {
  const ProPurchase(this.kind, {this.note, this.badge});
  final ProPurchaseKind kind;

  /// 還要告訴使用者的事（未登入時買的、要等伺服器開通）
  final String? note;

  /// kind 是 event 時的那一枚
  final BadgeKind? badge;
}

const _ink = Color(0xFF2B2024);

/// 每一種方案的排場
class _Style {
  const _Style({
    required this.title,
    required this.sub,
    required this.medal,
    required this.confetti,
    required this.bursts,
    this.turns = 0,
    this.from = -180,
    this.button = '開始使用',
    this.unlocks = true,
  });
  final String title, sub, button;

  /// 有解鎖 Pro 功能，下面列出來；只送徽章的沒有，徽章就放大一點
  final bool unlocks;

  /// 中央那枚徽章；look 是外框等級
  final BadgeKind medal;

  final List<Color> confetti;

  /// 每一波彩帶的張數和開始時間
  final List<(int, double)> bursts;
  final double turns;

  /// 徽章從多遠的地方進來（正的是從下面往上衝，一開始就是原本大小）
  final double from;

  static _Style of(ProPurchase p) => switch (p.kind) {
    ProPurchaseKind.juango => const _Style(
      title: '歡迎加入捲字 Pro',
      sub: '以下功能已全部解鎖',
      medal: BadgeKind('pro', '捲字 Pro', '', '', [1], look: 3, back: 'Pro'),
      confetti: [
        Color(0xFFE5485D),
        Color(0xFFFFF8EA),
        Color(0xFF4C9BD0),
        Color(0xFF3FA287),
      ],
      bursts: [(44, .45)],
      turns: 1,
    ),
    ProPurchaseKind.gos => const _Style(
      title: '歡迎加入 GOs PRO',
      sub: '捲字與 GOs PRO 合作服務已全部解鎖',
      medal: BadgeKind('gos', 'GOs PRO', '', '', [1], look: 5, back: 'GOs'),
      confetti: [
        Color(0xFFF0BC3C),
        Color(0xFFFFE08A),
        Color(0xFFB79BF0),
        Color(0xFF8FE3EC),
      ],
      bursts: [(60, .6), (40, 1.3), (40, 2.0)],
      turns: 2,
    ),
    ProPurchaseKind.pass180 => const _Style(
      title: '考前衝刺開始',
      sub: '捲字 Pro 180 天，不自動續訂',
      medal: BadgeKind('pass180', '考前衝刺包', '', '', [1], look: 4, back: '180'),
      confetti: [Color(0xFFF58A3C), Color(0xFFFFD257), Color(0xFFFFF8EA)],
      bursts: [(36, .7)],
      from: 520,
    ),
    ProPurchaseKind.mars => const _Style(
      title: '感謝您的贊助',
      sub: '已取得「火星贊助者」徽章\n可在「我的 › 成就」查看',
      medal: BadgeKind.mars,
      confetti: [Color(0xFFFFD257), Color(0xFFE0693F), Color(0xFFE5485D)],
      bursts: [(30, .6)],
      turns: 1,
      from: 0,
      button: '完成',
      unlocks: false,
    ),
    // 文字、彩帶和登場方式是後台設定的（supabase/59_活動徽章.sql）
    ProPurchaseKind.event => _Style(
      title: p.badge?.party?.title ?? '',
      sub: p.badge?.party?.sub ?? '',
      medal: p.badge ?? BadgeKind.mars,
      confetti: p.badge?.party?.confetti ?? const [Color(0xFFFFD257)],
      bursts: const [(40, .6), (30, 1.3)],
      turns: p.badge?.party?.turns ?? 1,
      from: switch (p.badge?.party?.enter) {
        'rise' => 520,
        'drop' => -180,
        _ => 0,
      },
      button: '完成',
      unlocks: false,
    ),
  };
}

class ProCelebrationPage extends StatefulWidget {
  const ProCelebrationPage(this.purchase, {super.key});
  final ProPurchase purchase;

  @override
  State<ProCelebrationPage> createState() => _ProCelebrationPageState();
}

class _ProCelebrationPageState extends State<ProCelebrationPage>
    with SingleTickerProviderStateMixin {
  /// 開始到現在幾秒，所有動畫都照這個時間畫
  final _time = ValueNotifier(0.0);

  /// 徽章的中心在畫面上的位置：彩帶從這裡噴出來
  final _center = ValueNotifier(Offset.zero);
  final _medal = GlobalKey();
  final _scene = GlobalKey();
  late final Ticker _ticker = createTicker(
    (d) => _time.value = d.inMicroseconds / 1e6,
  );
  bool _still = false;

  static const _features = [
    (SFIcons.infinity, '「我的單字」不限數量'),
    (SFIcons.characterBubble, '雲端 AI 翻譯、例句與掃描校對'),
    (SFIcons.boltFill, '單字對戰不限場次'),
    (SFIcons.booksVertical, '課文書架與課本單字不限課數'),
    (SFIcons.chartBar, '進階分析'),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    if (_still) {
      // 減少動態效果：直接是最後的樣子
      if (_ticker.isActive) _ticker.stop();
      _time.value = 100;
    } else if (!_ticker.isActive) {
      Feedback2.light();
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    _center.dispose();
    super.dispose();
  }

  void _locate() {
    if (!mounted) return;
    final m = _medal.currentContext?.findRenderObject() as RenderBox?;
    final s = _scene.currentContext?.findRenderObject() as RenderBox?;
    if (m == null || s == null || !m.hasSize) return;
    _center.value = m.localToGlobal(m.size.center(Offset.zero), ancestor: s);
  }

  /// [at] 秒開始、花 [length] 秒從 0 到 1（先快後慢，不回彈）
  static double _ease(double t, double at, double length) =>
      Curves.easeOutCubic.transform(((t - at) / length).clamp(0.0, 1.0));

  Widget _rise(double at, Widget child) => ValueListenableBuilder(
    valueListenable: _time,
    child: child,
    builder: (_, t, child) {
      final v = _ease(t, at, .4);
      return Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - v)),
          child: child,
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final s = _Style.of(widget.purchase);
    final p = Palette.of(context);
    final note = widget.purchase.note;
    WidgetsBinding.instance.addPostFrameCallback((_) => _locate());
    return Stack(
      key: _scene,
      children: [
        SafeArea(
          child: Column(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, c) => SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: c.maxHeight),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(height: 20),
                          _coin(s, s.unlocks ? 180 : 220),
                          SizedBox(height: s.unlocks ? 18 : 28),
                          _rise(
                            .6,
                            Column(
                              children: [
                                Semantics(
                                  header: true,
                                  child: Text(
                                    s.title,
                                    textAlign: TextAlign.center,
                                    style: ts(30, w: w7, c: p.ink),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  s.sub,
                                  textAlign: TextAlign.center,
                                  style: ts(F.sub, w: w6, c: p.sec),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                          if (s.unlocks) _unlocked(p),
                          if (note != null) ...[
                            const SizedBox(height: 14),
                            _rise(
                              1.8,
                              Text(
                                note,
                                textAlign: TextAlign.center,
                                style: ts(F.foot, w: w6, c: p.sec),
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                child: Builder(
                  builder: (context) => PrimaryButton(
                    label: s.button,
                    width: double.infinity,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (!_still)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(painter: _Confetti(_time, _center, s)),
              ),
            ),
          ),
      ],
    );
  }

  Widget _coin(_Style s, double size) => ExcludeSemantics(
    child: SizedBox.square(
      key: _medal,
      dimension: size,
      child: ValueListenableBuilder(
        valueListenable: _time,
        child: MedalCoin(kind: s.medal, tier: 1, size: size),
        builder: (_, t, child) {
          final v = _ease(t, 0, .7);
          final turn = _still ? 0.0 : _ease(t, 0, 1.1) * s.turns * 2 * pi;
          final kind = widget.purchase.kind;
          final rocket = kind == ProPurchaseKind.pass180;
          // 衝刺包從下面衝上來，之後還在微微上下飄
          final float = rocket && !_still ? sin(t * 2.4) * 4 * v : 0.0;
          return Transform.translate(
            offset: Offset(0, float + (1 - v) * s.from),
            child: Transform.scale(
              scale: s.from > 0 ? 1 : .2 + .8 * v,
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, .002)
                  ..rotateY(turn),
                child: Opacity(opacity: v, child: child),
              ),
            ),
          );
        },
      ),
    ),
  );

  /// 解鎖的功能，一項一項浮出來
  Widget _unlocked(Palette p) => _rise(
    .6,
    InkBox(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        children: [
          for (final (i, f) in _features.indexed) ...[
            if (i > 0) const SizedBox(height: 14),
            _rise(
              .7 + .12 * (i + 1),
              Row(
                children: [
                  SizedBox(
                    width: 24,
                    child: Icon(f.$1, size: 20, color: p.accent),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(f.$2, style: ts(F.sub, w: w6)),
                  ),
                  const SizedBox(width: 8),
                  Icon(SFIcons.checkmark, size: 15, color: p.accent),
                ],
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

/// 固定的亂數：每次播的樣子都一樣，兩個平台也一樣
double _noise(int i, int k) {
  final v = sin(i * 12.9898 + k * 78.233) * 43758.5453;
  return v - v.floorToDouble();
}

Paint _pen(double w, [Color c = _ink]) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeJoin = StrokeJoin.round
  ..strokeCap = StrokeCap.round;

/// 從徽章附近往外噴、受重力往下掉的彩帶
class _Confetti extends CustomPainter {
  _Confetti(this.time, this.center, this.s) : super(repaint: time);
  final ValueNotifier<double> time;
  final ValueNotifier<Offset> center;
  final _Style s;

  @override
  void paint(Canvas canvas, Size size) {
    var i = 0;
    for (final (count, at) in s.bursts) {
      final u = time.value - at;
      for (var n = 0; n < count; n++) {
        i++;
        if (u <= 0 || u >= 3.4) continue;
        final angle = _noise(i, 1) * 2 * pi, speed = 160 + 300 * _noise(i, 2);
        final out = (1 - exp(-1.6 * u)) / 1.6;
        final x = center.value.dx + cos(angle) * speed * out;
        final y =
            center.value.dy + (sin(angle) * speed - 170) * out + 95 * u * u;
        final w = 8 + 5 * _noise(i, 3);
        final flip = cos(u * (3 + 5 * _noise(i, 4))).abs();
        final alpha = u > 2.6 ? max(0.0, (3.4 - u) / .8) : 1.0;
        final rect = Rect.fromLTWH(
          -w / 2,
          -w * flip * .8,
          w,
          max(1.5, w * 1.6 * flip),
        );
        final path = Path();
        i % 3 == 0
            ? path.addOval(rect)
            : path.addRRect(
                RRect.fromRectAndRadius(rect, const Radius.circular(1.5)),
              );
        canvas
          ..save()
          ..translate(x, y)
          ..rotate(u * 4 * (_noise(i, 5) - .5))
          ..drawPath(
            path,
            Paint()
              ..color = s.confetti[i % s.confetti.length].withValues(
                alpha: alpha,
              ),
          )
          ..drawPath(path, _pen(1.6, _ink.withValues(alpha: alpha)))
          ..restore();
      }
    }
  }

  @override
  bool shouldRepaint(_Confetti old) => old.s != s;
}
