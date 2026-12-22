// 成就徽章的畫法，和 iOS 的 Badges.swift 相同。圖在 badge_art.dart（tools/badges/build.py 產生）：
// 100×100 的格子，每一層是 [填色, 線色, 線寬, 路徑]，路徑只有絕對座標的 M L C Z。
import 'dart:convert';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'badge_art.dart';
import 'cloud.dart';
import 'models.dart';
import 'services.dart' show Feedback2;
import 'sf_icons.dart';
import 'squircle.dart';
import 'theme.dart';
import 'widgets.dart';

class _Layer {
  _Layer(List<dynamic> l)
    : fill = l[0] as String,
      stroke = l[1] as String,
      width = (l[2] as num).toDouble(),
      path = _parse(l[3] as String);
  final String fill, stroke;
  final double width;
  final Path path;

  static final _part = RegExp(r'([MLCZ])([^MLCZ]*)');
  static Path _parse(String d) {
    final p = Path();
    for (final m in _part.allMatches(d)) {
      final v = [
        for (final s in m[2]!.split(' '))
          if (s.isNotEmpty) double.parse(s),
      ];
      switch (m[1]) {
        case 'M':
          p.moveTo(v[0], v[1]);
        case 'L':
          p.lineTo(v[0], v[1]);
        case 'C':
          p.cubicTo(v[0], v[1], v[2], v[3], v[4], v[5]);
        case 'Z':
          p.close();
      }
    }
    return p;
  }
}

class _Art {
  _Art(Map<String, dynamic> j)
    : metal = [
        for (final m in j['metal'] as List)
          [for (final c in m as List) hex(c as String)],
      ],
      frames = [for (final f in j['frames'] as List) _layers(f as List)],
      tops = [for (final f in j['tops'] as List) _layers(f as List)],
      faces = {
        for (final MapEntry(:key, :value)
            in (j['faces'] as Map<String, dynamic>).entries)
          key: BadgeFace._(
            hex((value as Map)['color'] as String),
            _layers(value['art'] as List),
          ),
      },
      disc = Rect.fromCircle(
        center: Offset(
          ((j['face'] as List)[0] as num).toDouble(),
          ((j['face'] as List)[1] as num).toDouble(),
        ),
        radius: ((j['face'] as List)[2] as num).toDouble(),
      );
  final List<List<Color>> metal;
  final List<List<_Layer>> frames;

  /// 畫在正面圓框上面的（第 5 級的皇冠）
  final List<List<_Layer>> tops;
  final Map<String, BadgeFace> faces;
  final Rect disc;

  static List<_Layer> _layers(List<dynamic> l) => [
    for (final x in l) _Layer(x as List),
  ];
  static Color hex(String s) {
    if (s.length != 7 || s[0] != '#') throw FormatException('不是色碼', s);
    return Color(0xFF000000 | int.parse(s.substring(1), radix: 16));
  }

  static final shared = _Art(jsonDecode(badgeArtJson) as Map<String, dynamic>);
}

/// 徽章正面的底色和插畫
class BadgeFace {
  BadgeFace._(this.color, this._art);
  final Color color;
  final List<_Layer> _art;
}

/// 拿到活動徽章時的慶祝畫面，後台設定的
class BadgeParty {
  BadgeParty._(Map<String, dynamic> j)
    : title = j['title'] as String,
      sub = j['sub'] as String? ?? '',
      enter = j['enter'] as String? ?? '',
      turns = (j['turns'] as num? ?? 1).toDouble(),
      rev = j['rev'] as String? ?? '',
      confetti = [
        for (final c in j['confetti'] as List? ?? const [])
          _Art.hex(c as String),
      ] {
    if (confetti.isEmpty) confetti.add(const Color(0xFFFFD257));
  }
  final String title, sub, enter;
  final double turns;
  final List<Color> confetti;

  /// 換了就再播一次（後台按「先發給自己」）
  final String rev;
}

const eventBadgePrefix = 'event-';

/// 伺服器傳來的活動徽章（supabase/59_活動徽章.sql 的 my_badges、dev_badges）。
/// 名稱、圖案、慶祝畫面都在後台設定，App 只負責畫，所以新活動不用改 App。一枚一枚看，壞掉的略過
List<BadgeKind> eventBadges(List<Object?> list) {
  final out = <BadgeKind>[];
  for (final x in list) {
    try {
      final j = (x as Map).cast<String, dynamic>();
      final id = j['id'] as String;
      final art = _Art._layers(j['art'] as List);
      if (!id.startsWith(eventBadgePrefix) || art.isEmpty) continue;
      out.add(
        BadgeKind(
          id,
          j['title'] as String,
          j['note'] as String? ?? '',
          '',
          const [1],
          look: (j['look'] as num? ?? 3).toInt().clamp(1, 5),
          back: j['back'] as String? ?? '',
          face: BadgeFace._(_Art.hex(j['color'] as String), art),
          party: j['party'] is Map
              ? BadgeParty._((j['party'] as Map).cast<String, dynamic>())
              : null,
          got: j['earned'] != false,
          ended: j['ended'] == true,
        ),
      );
    } catch (e) {
      debugPrint('活動徽章看不懂，略過：$e');
    }
  }
  return out;
}

/// 徽章的一面。tier 0 是還沒拿到：同一張圖只留淡淡的輪廓
class _MedalPainter extends CustomPainter {
  _MedalPainter(this.kind, this.tier, this.back, this.shadow, this.sec);
  final BadgeKind kind;
  final int tier;
  final bool back;
  final Color shadow, sec;

  static const _ink = Color(0xFF2B2024);

  @override
  void paint(Canvas canvas, Size size) {
    final art = _Art.shared, face = kind.face ?? art.faces[kind.id]!;
    final level = kind.look ?? tier;
    final metal = art.metal[level.clamp(1, 5) - 1];
    // 皇冠、緞帶和陰影會稍微超出 100×100，縮一點才不會被切掉
    canvas
      ..scale(size.width / 106)
      ..translate(2, 2.5);
    Paint fill(Color c) => Paint()..color = c;
    Paint pen(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    Color color(String s) => switch (s) {
      'm' => metal[0],
      'l' => metal[1],
      'd' => metal[2],
      _ => _Art.hex(s),
    };
    void draw(List<_Layer> layers) {
      for (final l in layers) {
        if (l.fill.isNotEmpty) canvas.drawPath(l.path, fill(color(l.fill)));
        if (l.stroke.isNotEmpty) {
          canvas.drawPath(l.path, pen(color(l.stroke), l.width));
        }
      }
    }

    void number(Color c) {
      final words = kind.look != null;
      final s = words ? kind.back : '${kind.tiers[max(tier, 1) - 1]}';
      final t = TextPainter(
        text: TextSpan(
          text: s,
          style: ts(
            words
                // 背面的字最多寬 50（圓內徑 58）：中文算一個字寬，英文數字算 0.6。後台可以寫 4 個中文字
                ? min(
                    20.0,
                    50 /
                        max(
                          1,
                          s.runes.fold(0.0, (n, r) => n + (r < 128 ? .6 : 1)),
                        ),
                  )
                : const [30.0, 30.0, 30.0, 24.0, 19.0, 15.0][min(s.length, 5)],
            w: w7,
            c: c,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      t.paint(canvas, art.disc.center - Offset(t.width / 2, t.height / 2));
      t.dispose();
    }

    if (tier == 0) {
      final ring = art.frames[0][0].path;
      canvas.drawPath(ring, fill(sec.withValues(alpha: .10)));
      for (final m in ring.computeMetrics()) {
        final n = (m.length / 12).round(), step = m.length / n;
        for (var i = 0; i < n; i++) {
          canvas.drawPath(
            m.extractPath(i * step, i * step + step / 2),
            pen(sec.withValues(alpha: .45), 2.6),
          );
        }
      }
      if (back) return number(sec);
      for (final l in face._art.where((l) => l.stroke.isNotEmpty)) {
        if (l.fill.isNotEmpty) {
          canvas.drawPath(l.path, fill(sec.withValues(alpha: .14)));
        }
        canvas.drawPath(
          l.path,
          pen(sec.withValues(alpha: .55), min(l.width, 2.4)),
        );
      }
      return;
    }
    final frame = art.frames[min(level, 5) - 1];
    final tops = art.tops[min(level, 5) - 1];
    canvas
      ..save()
      ..translate(2.6, 3.4);
    for (final l in [...frame, ...tops]) {
      if (l.fill.isEmpty || l.stroke.isEmpty) continue;
      canvas
        ..drawPath(l.path, fill(shadow))
        ..drawPath(l.path, pen(shadow, l.width));
    }
    canvas.restore();
    draw(frame);
    canvas.drawOval(art.disc, fill(back ? metal[1] : face.color));
    back ? number(_ink) : draw(face._art);
    canvas.drawOval(art.disc, pen(_ink, 3));
    draw(tops);
  }

  @override
  bool shouldRepaint(_MedalPainter old) =>
      old.kind != kind ||
      old.tier != tier ||
      old.back != back ||
      old.shadow != shadow ||
      old.sec != sec;
}

/// 一枚徽章，點了轉一圈（不回彈）；轉到背面時是刻著數字的那面
class MedalCoin extends StatefulWidget {
  const MedalCoin({
    super.key,
    required this.kind,
    required this.tier,
    this.size = 64,
    this.onTap,
  });
  final BadgeKind kind;
  final int tier;
  final double size;
  final VoidCallback? onTap;

  @override
  State<MedalCoin> createState() => _MedalCoinState();
}

class _MedalCoinState extends State<MedalCoin>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  );

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        Feedback2.light();
        widget.onTap?.call();
        if (!MediaQuery.disableAnimationsOf(context)) _spin.forward(from: 0);
      },
      child: AnimatedBuilder(
        animation: _spin,
        builder: (context, _) {
          final a = Curves.easeInOutCubic.transform(_spin.value) * 2 * pi;
          final back = cos(a) < 0;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, .002)
              // 背面多轉半圈，數字才不會左右相反
              ..rotateY(back ? a + pi : a),
            child: CustomPaint(
              size: Size.square(widget.size),
              painter: _MedalPainter(
                widget.kind,
                widget.tier,
                back,
                p.inkShadow,
                p.sec,
              ),
            ),
          );
        },
      ),
    );
  }
}

class BadgeMedal extends StatelessWidget {
  const BadgeMedal({
    super.key,
    required this.kind,
    required this.value,
    this.size = 64,
    this.onTap,
  });
  final BadgeKind kind;
  final int value;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final tier = kind.earned(value);
    return Semantics(
      label: kind.look != null
          ? '${kind.title}，${tier > 0
                ? '已取得'
                : kind.ended
                ? '活動已結束'
                : '尚未取得'}'
          : '${kind.title}，${tier > 0 ? '第 $tier 級（共 ${kind.tiers.length} 級）' : '還沒達成'}，$value / ${kind.next(value)} ${kind.unit}',
      hint: kind.note,
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MedalCoin(kind: kind, tier: tier, size: size, onTap: onTap),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                kind.title,
                style: ts(F.cap, w: w6, c: tier > 0 ? p.ink : p.sec),
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                kind.look != null
                    ? (tier > 0
                          ? '已取得'
                          : kind.ended
                          ? '已結束'
                          : '尚未取得')
                    : '$value / ${kind.next(value)} ${kind.shortUnit}',
                style: ts(F.cap2, w: w6, c: p.sec),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 離下一級還差多少的細進度條
class ThinBar extends StatelessWidget {
  const ThinBar({super.key, required this.value, this.ghost, this.height = 5});
  final double value, height;

  /// 淺色的一段，畫在 [value] 後面（預估的進度）
  final double? ghost;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ClipPath(
      clipper: ShapeBorderClipper(shape: SquircleBorder(radius: 3)),
      child: Container(
        height: height,
        color: p.sec.withValues(alpha: .15),
        alignment: Alignment.centerLeft,
        child: Stack(
          children: [
            for (final (v, a) in [
              if (ghost != null) (ghost!, .4),
              (value, 1.0),
            ])
              FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: v,
                heightFactor: 1,
                child: ColoredBox(color: p.accent.withValues(alpha: a)),
              ),
          ],
        ),
      ),
    );
  }
}

/// 放手後照原本的力道滑，停在完整的一枚上（和 iOS 的 viewAligned 一樣）
class _SnapPhysics extends ClampingScrollPhysics {
  const _SnapPhysics(this.item, {super.parent});
  final double item;

  @override
  _SnapPhysics applyTo(ScrollPhysics? ancestor) =>
      _SnapPhysics(item, parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(ScrollMetrics p, double velocity) {
    final free = super.createBallisticSimulation(p, velocity);
    final end = free?.x(double.infinity) ?? p.pixels;
    final target = ((end / item).round() * item).clamp(
      p.minScrollExtent,
      p.maxScrollExtent,
    );
    if ((target - p.pixels).abs() < .5) return null;
    return ScrollSpringSimulation(
      spring,
      p.pixels,
      target,
      velocity,
      tolerance: toleranceFor(p),
    );
  }
}

/// 「我的」的成就卡：左右滑看已經拿到的和活動，點標題進全部徽章的頁面
class BadgeShelf extends StatelessWidget {
  const BadgeShelf({super.key, required this.stats, required this.share});
  final Stats stats;
  final Widget share;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final all = BadgeKind.visible;
    // 正在進行、還沒拿到的活動排最前面，再來是活動徽章和火星贊助者，其餘等級高的在前；結束了沒拿到的在最後
    final running = all.where((k) => !k.got && !k.ended);
    final missed = all.where((k) => !k.got && k.ended);
    final earned = [
      ...all.where((k) => k.look != null && k.got),
      for (final k in BadgeKind.best(BadgeKind.all.length, stats))
        if (k.earned(k.value(stats)) > 0) k,
    ];
    void open() => pushPage(context, BadgesPage(stats: stats));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: Tap(
                  onTap: open,
                  child: SizedBox(
                    height: 32,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text('成就', style: ts(F.headline, w: w7)),
                        ),
                        Text(
                          '已取得 ${earned.length} / ${all.length}',
                          style: ts(F.cap, w: w6, c: p.sec),
                        ),
                        const SizedBox(width: 6),
                        Icon(SFIcons.chevronRight, size: 14, color: p.ter),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              share,
            ],
          ),
        ),
        const SizedBox(height: 7),
        if (running.isEmpty && earned.isEmpty && missed.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Tap(
              onTap: open,
              child: SizedBox(
                width: double.infinity,
                height: 44,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('尚未取得徽章，點這裡看有哪些', style: ts(F.sub, c: p.sec)),
                ),
              ),
            ),
          )
        else
          // 寬度和標題對齊，滑動時不會蓋到卡片的邊框；一排四枚完整的（寬螢幕放得下就多幾枚）
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: LayoutBuilder(
              builder: (context, c) {
                final w = c.maxWidth / max(4, c.maxWidth ~/ 88);
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: _SnapPhysics(w),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final k in [...running, ...earned, ...missed])
                        SizedBox(
                          width: w,
                          child: BadgeMedal(
                            kind: k,
                            value: k.value(stats),
                            size: min(70, w - 4),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// 全部徽章：上面放大看選到的那枚（五個等級、還差多少），下面是全部，點了會轉
class BadgesPage extends StatefulWidget {
  const BadgesPage({super.key, required this.stats});
  final Stats stats;

  @override
  State<BadgesPage> createState() => _BadgesPageState();
}

class _BadgesPageState extends State<BadgesPage> {
  String? _picked;

  /// 開著這頁時活動徽章可能剛拿到，要跟著換
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Cloud.shared,
    builder: (context, _) => _page(context),
  );

  Widget _page(BuildContext context) => NavPage(
    title: '成就',
    large: true,
    slivers: [
      Sec(
        children: [
          _detail(
            Palette.of(context),
            BadgeKind.visible.where((k) => k.id == _picked).firstOrNull ??
                BadgeKind.best(1, widget.stats).first,
          ),
        ],
      ),
      Sec(
        header: '全部徽章',
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
            child: LayoutBuilder(
              builder: (context, c) {
                final columns = c.maxWidth > 480 ? 6 : 4;
                final all = BadgeKind.visible;
                return Column(
                  children: [
                    for (var i = 0; i < all.length; i += columns) ...[
                      if (i > 0) const SizedBox(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var j = i; j < i + columns; j++)
                            Expanded(
                              // 最後一排不滿時留空位，每枚才一樣寬
                              child: j >= all.length
                                  ? const SizedBox()
                                  : BadgeMedal(
                                      kind: all[j],
                                      value: all[j].value(widget.stats),
                                      size: min(68, c.maxWidth / columns - 4),
                                      onTap: () =>
                                          setState(() => _picked = all[j].id),
                                    ),
                            ),
                        ],
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ],
  );

  Widget _detail(Palette p, BadgeKind k) {
    final v = k.value(widget.stats), tier = k.earned(v), next = k.next(v);
    final top = tier >= k.tiers.length;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      child: Column(
        children: [
          MedalCoin(kind: k, tier: tier, size: 148),
          const SizedBox(height: 10),
          Text(k.title, style: ts(F.title2, w: w7)),
          const SizedBox(height: 10),
          Text(
            k.note,
            textAlign: TextAlign.center,
            style: ts(F.sub, c: p.sec),
          ),
          if (!k.got && (k.ended || !Cloud.shared.signedIn)) ...[
            const SizedBox(height: 10),
            Text(
              k.ended ? '活動已結束' : '登入並同步後才能取得',
              style: ts(F.foot, w: w6, c: p.sec),
            ),
          ],
          if (k.look == null) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                for (final (i, goal) in k.tiers.indexed)
                  Expanded(
                    child: Semantics(
                      label:
                          '第 ${i + 1} 級，$goal ${k.unit}，${i < tier ? '已取得' : '尚未取得'}',
                      child: ExcludeSemantics(
                        child: Column(
                          children: [
                            Opacity(
                              opacity: i < tier ? 1 : .35,
                              child: MedalCoin(kind: k, tier: i + 1, size: 46),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '$goal ${k.shortUnit}',
                              maxLines: 1,
                              style: ts(
                                F.cap,
                                w: w6,
                                c: i < tier ? p.ink : p.sec,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            ThinBar(value: top ? 1 : v / next),
            const SizedBox(height: 10),
            Text(
              top
                  ? '目前 $v ${k.unit}，已達最高級'
                  : '目前 $v ${k.unit}，再 ${next - v} ${k.unit}升到第 ${tier + 1} 級',
              textAlign: TextAlign.center,
              style: ts(F.foot, w: w6, c: p.sec),
            ),
          ],
        ],
      ),
    );
  }
}
