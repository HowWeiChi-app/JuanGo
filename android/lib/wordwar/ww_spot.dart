// 教學關的聚光燈：依序把畫面上的一塊亮出來，其餘壓暗，旁邊給說明
import 'dart:async';
import 'package:material_ui/material_ui.dart';

class WWSpotStep {
  final String id, title, text;
  final GlobalKey key;
  const WWSpotStep(this.id, this.title, this.text, this.key);
}

Future<void> showSpotlight(BuildContext context, List<WWSpotStep> steps) async {
  final done = Completer<void>();
  late OverlayEntry entry;
  var i = 0;
  Future<void> show() async {
    while (i < steps.length && steps[i].key.currentContext == null) {
      i++;
    }
    if (i >= steps.length) {
      entry.remove();
      done.complete();
      return;
    }
    await Scrollable.ensureVisible(steps[i].key.currentContext!, alignment: .3, duration: const Duration(milliseconds: 250));
    entry.markNeedsBuild();
  }

  entry = OverlayEntry(builder: (c) {
    if (i >= steps.length) return const SizedBox();
    final s = steps[i];
    final box = s.key.currentContext?.findRenderObject() as RenderBox?;
    final size = MediaQuery.of(c).size;
    final r = box == null || !box.attached ? Rect.zero : (box.localToGlobal(Offset.zero) & box.size).inflate(6);
    final below = r.center.dy < size.height / 2;
    return Stack(children: [
      Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () {}, child: CustomPaint(painter: _Dim(r)))),
      Positioned(
        left: 16,
        right: 16,
        top: below ? r.bottom + 12 : null,
        bottom: below ? null : size.height - r.top + 12,
        child: Material(
          borderRadius: BorderRadius.circular(16),
          color: Theme.of(c).colorScheme.surface,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(s.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 4),
              Text(s.text),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                    onPressed: () {
                      i++;
                      show();
                    },
                    child: Text(i == steps.length - 1 ? '完成' : '下一步（${i + 1}/${steps.length}）')),
              ),
            ]),
          ),
        ),
      ),
    ]);
  });
  Overlay.of(context).insert(entry);
  await show();
  return done.future;
}

class _Dim extends CustomPainter {
  final Rect hole;
  _Dim(this.hole);
  @override
  void paint(Canvas canvas, Size size) {
    final p = Path()
      ..addRect(Offset.zero & size)
      ..addRRect(RRect.fromRectAndRadius(hole, const Radius.circular(14)))
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(p, Paint()..color = Colors.black.withValues(alpha: .6));
  }

  @override
  bool shouldRepaint(_Dim o) => o.hole != hole;
}
