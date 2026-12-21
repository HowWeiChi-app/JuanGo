// 掃描單字的選字頁（照 iOS 的 ScanView）：照片上框出字典裡有的字，點一下選取，按「加入」回傳選到的字。
// 加入的流程交給 showCandidates，配額和單字本的規則都在那邊。

import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';
import 'widgets.dart';
import 'word_scan.dart';

class ScanWordsPage extends StatefulWidget {
  const ScanWordsPage({
    super.key,
    required this.path,
    required this.photo,
    required this.words,
  });
  final String path;
  final ui.Size photo;
  final List<ScanWord> words;

  @override
  State<ScanWordsPage> createState() => _ScanWordsPageState();
}

class _ScanWordsPageState extends State<ScanWordsPage> {
  final _selected = <String>{};

  void _toggle(String key) => setState(() {
    _selected.contains(key) ? _selected.remove(key) : _selected.add(key);
  });

  Widget _box(ScanWord word, double w, double h, Palette p) {
    final r = word.box;
    final on = _selected.contains(word.key);
    final sx = w / widget.photo.width;
    final sy = h / widget.photo.height;
    return Positioned(
      left: r.left * sx,
      top: r.top * sy,
      width: r.width * sx,
      height: r.height * sy,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _toggle(word.key),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: on ? p.accent.withAlpha(72) : const Color(0x00000000),
            border: Border.all(
              color: on ? p.accent : p.accent.withAlpha(120),
              width: on ? 2 : 1,
            ),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final known = widget.words.where((w) => w.entry != null).toList();
    return NavPage(
      title: '掃描單字',
      close: true,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: LayoutBuilder(
              builder: (c, cons) {
                final w = cons.maxWidth;
                final h = w * widget.photo.height / widget.photo.width;
                return InteractiveViewer(
                  maxScale: 4,
                  child: SizedBox(
                    width: w,
                    height: h,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: Image.file(File(widget.path), fit: BoxFit.fill),
                        ),
                        for (final word in known) _box(word, w, h, p),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Text(
              known.isEmpty
                  ? '照片裡找不到字典裡的英文單字'
                  : '點一下框起來的字就能選取（已選 ${_selected.length} 個）',
              style: ts(F.foot, c: p.sec),
            ),
          ),
        ),
      ],
      bottom: _selected.isEmpty
          ? null
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: PillButton(
                height: 50,
                fill: p.accent,
                fg: p.onAccent,
                onTap: () => Navigator.of(context).pop(_selected.join('\n')),
                child: Text(
                  '加入 ${_selected.length} 個',
                  style: ts(F.headline, w: w6, c: p.onAccent),
                ),
              ),
            ),
    );
  }
}
